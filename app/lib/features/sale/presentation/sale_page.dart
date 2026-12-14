import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../components/ui/primitives.dart';
import '../../../components/ui/qr_code.dart';
import '../../../core/qr/qr_payload.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money_format.dart';
import '../../../core/utils/uuid.dart';
import '../../../data/local/app_database.dart';
import '../../auth/domain/session_user.dart';
import '../../catalogue/data/catalogue_remote.dart';
import '../../catalogue/data/catalogue_repository.dart';
import '../../catalogue/domain/catalogue_item.dart';
import '../domain/sale_cart.dart';
import 'barcode_scanner_page.dart';

/// Full register: catalogue on the left, cart and checkout on the right.
class SalePage extends StatefulWidget {
  const SalePage({
    super.key,
    required this.user,
    required this.onLogout,
    this.catalogue,
    this.catalogueRepository,
    this.saleDao,
    this.syncState = SyncBadgeState.offline,
    this.pendingSyncCount = 0,
  });

  final SessionUser user;
  final Future<void> Function() onLogout;
  final CatalogueRemote? catalogue;
  final CatalogueRepository? catalogueRepository;
  final LocalSaleDao? saleDao;
  final SyncBadgeState syncState;
  final int pendingSyncCount;

  @override
  State<SalePage> createState() => _SalePageState();
}

class _SalePageState extends State<SalePage> {
  final _search = TextEditingController();
  final _cart = ValueNotifier(const SaleCart());

  List<CatalogueCategory> _categories = const [];
  List<SaleItem> _items = const [];
  int? _selectedCategoryId;
  bool _loading = true;
  bool _committing = false;
  late int _pendingSyncCount = widget.pendingSyncCount;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadCatalogue();
  }

  @override
  void dispose() {
    _search.dispose();
    _cart.dispose();
    super.dispose();
  }

  Future<void> _loadCatalogue() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final repository = widget.catalogueRepository;
    if (repository != null) {
      try {
        final localItems = await repository.activeItems();
        if (localItems.isEmpty) {
          await repository.refresh(full: true);
        }
        final categories = await repository.activeCategories();
        final items = await repository.activeItems();
        if (!mounted) {
          return;
        }
        setState(() {
          _categories = categories;
          _items = items.map(_saleItemFromCatalogue).toList();
          _loading = false;
        });
        return;
      } catch (_) {
        if (!mounted) {
          return;
        }
        setState(() {
          _loading = false;
          _error =
              'Le catalogue local est vide et la synchronisation a échoué. Vérifiez la connexion puis réessayez.';
        });
        return;
      }
    }

    final catalogue = widget.catalogue;
    if (catalogue == null) {
      setState(() {
        _loading = false;
        _error = 'Le catalogue n’est pas encore disponible sur ce poste.';
      });
      return;
    }
    try {
      final categoriesFuture = catalogue.fetchCategories();
      final productsFuture = catalogue.fetchProducts();
      final categories = await categoriesFuture;
      final products = await productsFuture;
      if (!mounted) {
        return;
      }
      setState(() {
        _categories = categories
            .where((category) => category.active)
            .map((category) => CatalogueCategory(id: category.id, name: category.name))
            .toList();
        _items = products.map(_saleItemFromRemote).toList();
        _loading = false;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _error = 'Le catalogue n’est pas disponible. Vérifiez la connexion puis réessayez.';
      });
    }
  }

  SaleItem _saleItemFromCatalogue(CatalogueItem product) {
    return SaleItem(
      productId: product.id,
      categoryId: product.categoryId,
      name: product.name,
      barcode: product.barcode,
      unitPriceCents: product.priceCents,
      stockQuantity: product.stockQuantity,
      active: product.active,
    );
  }

  SaleItem _saleItemFromRemote(RemoteProduct product) {
    return SaleItem(
      productId: product.id,
      categoryId: product.categoryId,
      name: product.name,
      barcode: product.barcode,
      unitPriceCents: product.priceCents,
      stockQuantity: product.stockQuantity,
      active: product.active,
    );
  }

  List<SaleItem> get _visibleItems {
    final query = _search.text.trim().toLowerCase();
    return _items.where((item) {
      if (_selectedCategoryId != null && item.categoryId != _selectedCategoryId) {
        return false;
      }
      if (query.isEmpty) {
        return true;
      }
      return item.name.toLowerCase().contains(query) ||
          item.barcode.toLowerCase().contains(query);
    }).toList();
  }

  void _add(SaleItem item) {
    final current = _cart.value;
    final next = current.add(item);
    if (identical(current, next)) {
      _showStockWarning(item);
      return;
    }
    HapticFeedback.lightImpact();
    _cart.value = next;
  }

  void _showStockWarning(SaleItem item) {
    final message = item.stockQuantity <= 0
        ? '${item.name} est en rupture de stock.'
        : 'Stock insuffisant pour ${item.name} (${item.stockQuantity} disponible${item.stockQuantity > 1 ? 's' : ''}).';
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _onScan(String raw) {
    final value = extractProductBarcode(raw);
    if (value == null) {
      _showError('Code non reconnu pour un produit.');
      return;
    }
    for (final item in _items) {
      if (item.barcode == value) {
        _search.clear();
        if (mounted) {
          setState(() {});
        }
        _add(item);
        return;
      }
    }
    _search.clear();
    if (mounted) {
      setState(() {});
    }
    _showError('Produit introuvable pour ce code.');
  }

  Future<void> _openScanner() async {
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (context) => const BarcodeScannerPage(),
      ),
    );
    if (code != null && mounted) {
      _onScan(code);
    }
  }

  Future<void> _editLineDiscount(CartLine line) async {
    final value = await _askAmount(
      title: 'Remise sur ${line.item.name}',
      currentCents: line.discountCents,
      maximumCents: line.grossCents,
    );
    if (value != null) {
      _cart.value = _cart.value.setLineDiscount(line.item.productId, value);
    }
  }

  Future<void> _editGlobalDiscount() async {
    final cart = _cart.value;
    final maximum = cart.subtotalCents - cart.lineDiscountCents;
    final value = await _askAmount(
      title: 'Remise globale',
      currentCents: cart.globalDiscountCents,
      maximumCents: maximum,
    );
    if (value != null) {
      _cart.value = cart.setGlobalDiscount(value);
    }
  }

  Future<int?> _askAmount({
    required String title,
    required int currentCents,
    required int maximumCents,
  }) async {
    final controller = TextEditingController(
      text: currentCents == 0 ? '' : (currentCents / 100).toStringAsFixed(2),
    );
    final result = await showDialog<int>(
      context: context,
      builder: (dialogContext) {
        String? error;
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: Text(title),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Montant en MAD · maximum ${formatMad(maximumCents)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: controller,
                    autofocus: true,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Remise',
                      suffixText: 'MAD',
                      errorText: error,
                    ),
                    onSubmitted: (_) {
                      final cents = parseMadToCents(controller.text);
                      if (cents == null || cents > maximumCents) {
                        setDialogState(() => error = 'Montant invalide.');
                        return;
                      }
                      Navigator.of(dialogContext).pop(cents);
                    },
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Annuler'),
                ),
                FilledButton(
                  onPressed: () {
                    final cents = parseMadToCents(controller.text);
                    if (cents == null || cents > maximumCents) {
                      setDialogState(() => error = 'Montant invalide.');
                      return;
                    }
                    Navigator.of(dialogContext).pop(cents);
                  },
                  child: const Text('Appliquer'),
                ),
              ],
            );
          },
        );
      },
    );
    controller.dispose();
    return result;
  }

  Future<void> _openPayment() async {
    final cart = _cart.value;
    if (cart.isEmpty || _committing) {
      return;
    }
    final method = await showModalBottomSheet<PaymentMethod>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: DesignTokens.bgSurface,
      builder: (sheetContext) => _PaymentSheet(totalCents: cart.totalCents),
    );
    if (method == null || !mounted) {
      return;
    }

    _committing = true;
    String? uuid;
    try {
      uuid = await _commitSale(cart, method);
    } finally {
      _committing = false;
    }
    if (uuid == null || !mounted) {
      return;
    }

    HapticFeedback.mediumImpact();
    _cart.value = SaleCart.empty;
    _search.clear();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: DesignTokens.bgSurface,
      builder: (sheetContext) => _ReceiptSheet(
        uuid: uuid!,
        totalCents: cart.totalCents,
        itemCount: cart.itemCount,
        method: method,
      ),
    );
  }

  Future<String?> _commitSale(SaleCart cart, PaymentMethod method) async {
    final saleDao = widget.saleDao;
    if (saleDao == null) {
      _showError('L’enregistrement local n’est pas disponible sur ce poste.');
      return null;
    }
    final uuid = generateUuidV4();
    final now = DateTime.now().toUtc();
    try {
      await saleDao.createSale(
        uuid: uuid,
        paymentMethod: method.name.toUpperCase(),
        clientCreatedAt: now,
        reportedTotalCents: cart.totalCents,
        totalCents: cart.totalCents,
        globalDiscountCents: cart.globalDiscountCents,
        lines: cart.lines
            .map(
              (line) => LocalSaleLine(
                productId: line.item.productId,
                productName: line.item.name,
                quantity: line.quantity,
                unitPriceCents: line.item.unitPriceCents,
                discountCents: line.discountCents,
                lineTotalCents: line.lineTotalCents,
              ),
            )
            .toList(),
        now: now,
      );
    } on LocalSaleException {
      _showError('La vente n’a pas pu être enregistrée. Vérifiez le stock local.');
      return null;
    } catch (_) {
      _showError('La vente n’a pas pu être enregistrée localement. Réessayez.');
      return null;
    }

    if (mounted) {
      final soldQuantities = <int, int>{
        for (final line in cart.lines) line.item.productId: line.quantity,
      };
      final pending = await saleDao.pendingCount();
      if (!mounted) {
        return uuid;
      }
      setState(() {
        _pendingSyncCount = pending;
        _items = _items.map((item) {
          final sold = soldQuantities[item.productId] ?? 0;
          if (sold == 0) {
            return item;
          }
          return item.copyWith(stockQuantity: item.stockQuantity - sold);
        }).toList();
      });
    }
    return uuid;
  }

  void _showError(String message) {
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _openCartSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: DesignTokens.bgSurface,
      builder: (sheetContext) {
        return FractionallySizedBox(
          heightFactor: 0.94,
          child: _CartPane(
            cart: _cart,
            inSheet: true,
            onIncrement: (line) => _add(line.item),
            onDecrement: (line) => _cart.value = _cart.value.decrement(line.item.productId),
            onLineDiscount: _editLineDiscount,
            onGlobalDiscount: _editGlobalDiscount,
            onClear: () => _cart.value = SaleCart.empty,
            onCheckout: () {
              Navigator.of(sheetContext).pop();
              _openPayment();
            },
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final mobile = constraints.maxWidth < 720;
        return Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                _SaleTopBar(
                  user: widget.user,
                  search: _search,
                  syncState: _pendingSyncCount > 0
                      ? SyncBadgeState.offline
                      : widget.syncState,
                  pendingSyncCount: _pendingSyncCount,
                  onLogout: widget.onLogout,
                  onChanged: (_) => setState(() {}),
                  onSubmitted: _onScan,
                  onScan: _openScanner,
                ),
                Expanded(
                  child: mobile
                      ? _buildCatalogue(context)
                      : Row(
                          children: [
                            Expanded(child: _buildCatalogue(context)),
                            SizedBox(
                              width: (constraints.maxWidth * 0.38)
                                  .clamp(360.0, 520.0)
                                  .toDouble(),
                              child: _CartPane(
                                cart: _cart,
                                onIncrement: (line) => _add(line.item),
                                onDecrement: (line) =>
                                    _cart.value = _cart.value.decrement(line.item.productId),
                                onLineDiscount: _editLineDiscount,
                                onGlobalDiscount: _editGlobalDiscount,
                                onClear: () => _cart.value = SaleCart.empty,
                                onCheckout: _openPayment,
                              ),
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
          bottomNavigationBar: mobile
              ? ValueListenableBuilder<SaleCart>(
                  valueListenable: _cart,
                  builder: (context, cart, _) => _MobileCartBar(
                    cart: cart,
                    onViewCart: _openCartSheet,
                  ),
                )
              : null,
        );
      },
    );
  }

  Widget _buildCatalogue(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(DesignTokens.screenPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CategoryBar(
            categories: _categories,
            selectedId: _selectedCategoryId,
            onSelected: (id) => setState(() => _selectedCategoryId = id),
          ),
          const SizedBox(height: DesignTokens.gridGap),
          Expanded(child: _buildProductArea(context)),
        ],
      ),
    );
  }

  Widget _buildProductArea(BuildContext context) {
    if (_loading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(height: 10),
            Text('Chargement du catalogue…'),
          ],
        ),
      );
    }
    if (_error != null) {
      return Center(
        child: EmptyState(
          icon: Icons.cloud_off_outlined,
          title: 'Catalogue indisponible',
          message: _error!,
          action: FilledButton(
            onPressed: _loadCatalogue,
            child: const Text('Réessayer'),
          ),
        ),
      );
    }
    final items = _visibleItems;
    if (items.isEmpty) {
      return Center(
        child: EmptyState(
          icon: Icons.search_off_outlined,
          title: 'Aucun produit',
          message: _search.text.trim().isEmpty
              ? 'Aucun produit n’est disponible dans cette catégorie.'
              : 'Aucun produit ne correspond à cette recherche.',
        ),
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 820
            ? 4
            : constraints.maxWidth >= 560
                ? 3
                : 2;
        return GridView.builder(
          padding: EdgeInsets.zero,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: DesignTokens.gridGap,
            mainAxisSpacing: DesignTokens.gridGap,
            childAspectRatio: 1.25,
          ),
          itemCount: items.length,
          itemBuilder: (context, index) {
            final item = items[index];
            return _ProductTile(item: item, onTap: () => _add(item));
          },
        );
      },
    );
  }
}

class _SaleTopBar extends StatelessWidget {
  const _SaleTopBar({
    required this.user,
    required this.search,
    required this.syncState,
    required this.pendingSyncCount,
    required this.onLogout,
    required this.onChanged,
    required this.onSubmitted,
    required this.onScan,
  });

  final SessionUser user;
  final TextEditingController search;
  final SyncBadgeState syncState;
  final int pendingSyncCount;
  final Future<void> Function() onLogout;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onScan;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 720;
        final narrow = constraints.maxWidth < 1000;
        return Container(
          height: 56,
          padding: const EdgeInsets.symmetric(horizontal: DesignTokens.screenPadding),
          decoration: const BoxDecoration(
            color: DesignTokens.bgSurface,
            border: Border(bottom: BorderSide(color: DesignTokens.borderSubtle)),
          ),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Retour au tableau de bord',
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(Icons.arrow_back, size: 20),
                visualDensity: VisualDensity.compact,
              ),
              if (!compact) ...[
                const BrandMark(size: 26),
                const SizedBox(width: 8),
                Text('Caisse', style: theme.textTheme.titleMedium),
              ],
              const SizedBox(width: 12),
              Expanded(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: SizedBox(
                    height: 38,
                    child: TextField(
                      controller: search,
                      autofocus: true,
                      textInputAction: TextInputAction.search,
                      onChanged: onChanged,
                      onSubmitted: onSubmitted,
                      decoration: InputDecoration(
                        hintText: compact ? 'Produit' : 'Produit ou code-barres',
                        prefixIcon: const Icon(Icons.search, size: 19),
                        contentPadding: const EdgeInsets.symmetric(vertical: 8),
                        isDense: true,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: 'Scanner un code',
                onPressed: onScan,
                icon: const Icon(Icons.qr_code_scanner, size: 20),
              ),
              const SizedBox(width: 6),
              SyncStatusPill(
                state: syncState,
                pendingCount: pendingSyncCount,
                compact: constraints.maxWidth < 900,
              ),
              if (!narrow) ...[
                const SizedBox(width: 14),
                Text(
                  user.fullName,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: DesignTokens.textPrimary,
                  ),
                ),
              ],
              const SizedBox(width: 4),
              IconButton(
                tooltip: 'Se déconnecter',
                onPressed: onLogout,
                icon: const Icon(Icons.logout, size: 19),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CategoryBar extends StatelessWidget {
  const _CategoryBar({
    required this.categories,
    required this.selectedId,
    required this.onSelected,
  });

  final List<CatalogueCategory> categories;
  final int? selectedId;
  final ValueChanged<int?> onSelected;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          _CategoryChip(
            label: 'Tous',
            selected: selectedId == null,
            onTap: () => onSelected(null),
          ),
          for (final category in categories)
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: _CategoryChip(
                label: category.name,
                selected: selectedId == category.id,
                onTap: () => onSelected(category.id),
              ),
            ),
        ],
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: selected ? DesignTokens.bgSurfaceMuted : DesignTokens.bgSurface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
        side: BorderSide(
          color: selected ? DesignTokens.accentPrimary : DesignTokens.borderSubtle,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
        child: Container(
          constraints: const BoxConstraints(minWidth: 64, minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          child: Text(
            label,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: selected ? DesignTokens.accentPrimary : DesignTokens.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

class _ProductTile extends StatelessWidget {
  const _ProductTile({required this.item, required this.onTap});

  final SaleItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final unavailable = !item.active || item.stockQuantity <= 0;
    final low = item.active && item.stockQuantity > 0 && item.stockQuantity <= 5;
    final stockColor = unavailable
        ? DesignTokens.stockOut
        : low
            ? DesignTokens.stockLow
            : DesignTokens.textSecondary;
    final stockLabel = unavailable ? 'RUPTURE' : '${item.stockQuantity} u.';
    final stockDescription = unavailable
        ? 'Rupture de stock'
        : low
            ? 'Stock faible : ${item.stockQuantity}'
            : 'Stock : ${item.stockQuantity}';

    return Opacity(
      opacity: unavailable ? 0.55 : 1,
      child: Material(
        color: DesignTokens.bgSurface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(DesignTokens.radiusLg),
          side: const BorderSide(color: DesignTokens.borderSubtle),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: unavailable ? null : onTap,
          child: Padding(
            padding: const EdgeInsets.all(DesignTokens.cardPadding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    item.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  item.barcode,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.syncText.barcode,
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        formatMad(item.unitPriceCents),
                        style: context.syncText.priceTag,
                      ),
                    ),
                    Tooltip(
                      message: stockDescription,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                        decoration: BoxDecoration(
                          color: stockColor.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(DesignTokens.radiusSm),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.inventory_2_outlined, size: 11, color: stockColor),
                            const SizedBox(width: 3),
                            Text(
                              stockLabel,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: stockColor,
                                fontSize: 10,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CartPane extends StatelessWidget {
  const _CartPane({
    required this.cart,
    required this.onIncrement,
    required this.onDecrement,
    required this.onLineDiscount,
    required this.onGlobalDiscount,
    required this.onClear,
    required this.onCheckout,
    this.inSheet = false,
  });

  final ValueNotifier<SaleCart> cart;
  final ValueChanged<CartLine> onIncrement;
  final ValueChanged<CartLine> onDecrement;
  final ValueChanged<CartLine> onLineDiscount;
  final VoidCallback onGlobalDiscount;
  final VoidCallback onClear;
  final VoidCallback onCheckout;
  final bool inSheet;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ValueListenableBuilder<SaleCart>(
      valueListenable: cart,
      builder: (context, value, _) {
        return Container(
          decoration: BoxDecoration(
            color: DesignTokens.bgSurface,
            border: inSheet
                ? null
                : const Border(left: BorderSide(color: DesignTokens.borderSubtle)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  DesignTokens.cardPadding,
                  10,
                  DesignTokens.cardPadding,
                  10,
                ),
                child: Row(
                  children: [
                    Text('Panier', style: theme.textTheme.titleLarge),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${value.itemCount} article${value.itemCount > 1 ? 's' : ''}',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    if (!value.isEmpty)
                      TextButton(
                        onPressed: onClear,
                        child: const Text('Vider'),
                      ),
                  ],
                ),
              ),
              const Divider(),
              Expanded(
                child: value.isEmpty
                    ? const Center(
                        child: EmptyState(
                          icon: Icons.shopping_cart_outlined,
                          title: 'Panier vide',
                          message: 'Ajoutez un produit pour commencer la vente.',
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(DesignTokens.cardPadding),
                        itemCount: value.lines.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final line = value.lines[index];
                          return _CartLineTile(
                            line: line,
                            onIncrement: () => onIncrement(line),
                            onDecrement: () => onDecrement(line),
                            onDiscount: () => onLineDiscount(line),
                          );
                        },
                      ),
              ),
              _CartSummary(
                cart: value,
                onGlobalDiscount: onGlobalDiscount,
                onCheckout: onCheckout,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CartLineTile extends StatelessWidget {
  const _CartLineTile({
    required this.line,
    required this.onIncrement,
    required this.onDecrement,
    required this.onDiscount,
  });

  final CartLine line;
  final VoidCallback onIncrement;
  final VoidCallback onDecrement;
  final VoidCallback onDiscount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: DesignTokens.bgSurface,
        borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
        border: Border.all(color: DesignTokens.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      line.item.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      formatMad(line.item.unitPriceCents),
                      style: context.syncText.priceTag.copyWith(
                        color: DesignTokens.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                formatMad(line.lineTotalCents),
                style: context.syncText.priceTag,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _StepButton(
                icon: Icons.remove,
                tooltip: 'Retirer une unité',
                onPressed: onDecrement,
              ),
              SizedBox(
                width: 36,
                child: Text(
                  '${line.quantity}',
                  textAlign: TextAlign.center,
                  style: context.syncText.priceTag,
                ),
              ),
              _StepButton(
                icon: Icons.add,
                tooltip: 'Ajouter une unité',
                onPressed: onIncrement,
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                onPressed: onDiscount,
                icon: const Icon(Icons.percent, size: 16),
                label: Text(
                  line.discountCents == 0
                      ? 'Remise'
                      : '-${formatMad(line.discountCents)}',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: DesignTokens.touchTarget,
      height: DesignTokens.touchTarget,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon, size: 18),
        style: IconButton.styleFrom(
          side: const BorderSide(color: DesignTokens.borderSubtle),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
          ),
        ),
      ),
    );
  }
}

class _CartSummary extends StatelessWidget {
  const _CartSummary({
    required this.cart,
    required this.onGlobalDiscount,
    required this.onCheckout,
  });

  final SaleCart cart;
  final VoidCallback onGlobalDiscount;
  final VoidCallback onCheckout;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(DesignTokens.cardPadding),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: DesignTokens.borderSubtle)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _AmountRow(label: 'Sous-total', cents: cart.subtotalCents),
          if (cart.discountCents > 0) ...[
            const SizedBox(height: 4),
            _AmountRow(
              label: 'Remises',
              cents: -cart.discountCents,
              color: DesignTokens.statusSuccess,
            ),
          ],
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(child: Text('Total', style: theme.textTheme.titleMedium)),
              Text(formatMad(cart.totalCents), style: context.syncText.totalDisplay),
            ],
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: cart.isEmpty ? null : onGlobalDiscount,
              icon: const Icon(Icons.percent, size: 16),
              label: const Text('Remise globale'),
            ),
          ),
          const SizedBox(height: 4),
          SizedBox(
            height: DesignTokens.primaryCtaHeight,
            child: FilledButton(
              onPressed: cart.isEmpty ? null : onCheckout,
              style: FilledButton.styleFrom(
                backgroundColor: DesignTokens.actionCharge,
                foregroundColor: DesignTokens.textInverse,
                disabledBackgroundColor: DesignTokens.borderSubtle,
                disabledForegroundColor: DesignTokens.textSecondary,
              ),
              child: const Text('Valider le paiement'),
            ),
          ),
        ],
      ),
    );
  }
}

class _AmountRow extends StatelessWidget {
  const _AmountRow({required this.label, required this.cents, this.color});

  final String label;
  final int cents;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(color: color),
          ),
        ),
        Text(
          formatMad(cents),
          style: context.syncText.barcode.copyWith(
            color: color ?? DesignTokens.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _LabelValueRow extends StatelessWidget {
  const _LabelValueRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(child: Text(label, style: theme.textTheme.bodySmall)),
        Text(value, style: theme.textTheme.bodySmall),
      ],
    );
  }
}

class _MobileCartBar extends StatelessWidget {
  const _MobileCartBar({required this.cart, required this.onViewCart});

  final SaleCart cart;
  final VoidCallback onViewCart;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: DesignTokens.screenPadding),
      decoration: const BoxDecoration(
        color: DesignTokens.bgSurface,
        border: Border(top: BorderSide(color: DesignTokens.borderSubtle)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${cart.itemCount} article${cart.itemCount > 1 ? 's' : ''}',
                  style: theme.textTheme.bodySmall,
                ),
                Text(formatMad(cart.totalCents), style: context.syncText.priceTag),
              ],
            ),
          ),
          SizedBox(
            height: DesignTokens.touchTarget,
            child: OutlinedButton(
              onPressed: onViewCart,
              child: Text(cart.isEmpty ? 'Panier' : 'Voir le panier'),
            ),
          ),
        ],
      ),
    );
  }
}

enum PaymentMethod {
  cash('Espèces'),
  card('Carte bancaire'),
  other('Autre');

  const PaymentMethod(this.label);

  final String label;
}

class _PaymentSheet extends StatefulWidget {
  const _PaymentSheet({required this.totalCents});

  final int totalCents;

  @override
  State<_PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends State<_PaymentSheet> {
  PaymentMethod _method = PaymentMethod.cash;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text('Paiement', style: theme.textTheme.headlineSmall),
              const Spacer(),
              IconButton(
                tooltip: 'Fermer',
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close, size: 20),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text('Montant à encaisser', style: theme.textTheme.bodySmall),
          const SizedBox(height: 2),
          Text(formatMad(widget.totalCents), style: context.syncText.totalDisplay),
          const SizedBox(height: 18),
          Text('Mode de paiement', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final method in PaymentMethod.values)
                SizedBox(
                  height: DesignTokens.touchTarget,
                  child: ChoiceChip(
                    label: Text(method.label),
                    selected: _method == method,
                    showCheckmark: false,
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    onSelected: (_) => setState(() => _method = method),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: DesignTokens.primaryCtaHeight,
            child: FilledButton(
              onPressed: () => Navigator.of(context).pop(_method),
              style: FilledButton.styleFrom(
                backgroundColor: DesignTokens.actionCharge,
                foregroundColor: DesignTokens.textInverse,
              ),
              child: const Text('Confirmer le paiement'),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReceiptSheet extends StatelessWidget {
  const _ReceiptSheet({
    required this.uuid,
    required this.totalCents,
    required this.itemCount,
    required this.method,
  });

  final String uuid;
  final int totalCents;
  final int itemCount;
  final PaymentMethod method;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Icon(Icons.check_circle_outline, size: 40, color: DesignTokens.syncOnline),
          const SizedBox(height: 10),
          Text('Reçu de vente', textAlign: TextAlign.center, style: theme.textTheme.headlineSmall),
          const SizedBox(height: 4),
          Text(
            'Enregistrée localement · en attente de synchronisation',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(DesignTokens.cardPadding),
            decoration: BoxDecoration(
              color: DesignTokens.bgCanvas,
              borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
              border: Border.all(color: DesignTokens.borderSubtle),
            ),
            child: Column(
              children: [
                Text('RÉFÉRENCE', style: theme.textTheme.labelSmall),
                const SizedBox(height: 4),
                SelectableText(
                  uuid,
                  textAlign: TextAlign.center,
                  style: context.syncText.barcode.copyWith(color: DesignTokens.textPrimary),
                ),
                const SizedBox(height: 12),
                SyncPosQrCode(
                  data: saleReceiptQrPayload(uuid),
                  semanticsLabel: 'QR code du reçu $uuid',
                  size: 128,
                ),
                const SizedBox(height: 8),
                Text(
                  'Scannez pour retrouver ce reçu',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                const Divider(),
                const SizedBox(height: 10),
                _AmountRow(label: 'Total encaissé', cents: totalCents),
                const SizedBox(height: 4),
                _LabelValueRow(label: 'Articles', value: '$itemCount'),
                const SizedBox(height: 4),
                _LabelValueRow(label: 'Paiement', value: method.label),
              ],
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            height: DesignTokens.primaryCtaHeight,
            child: FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Nouvelle vente'),
            ),
          ),
        ],
      ),
    );
  }
}
