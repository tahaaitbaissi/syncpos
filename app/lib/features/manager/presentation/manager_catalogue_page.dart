import 'package:flutter/material.dart';

import '../../../components/ui/primitives.dart';
import '../../../components/ui/qr_code.dart';
import '../../../core/api/api_exception.dart';
import '../../../core/qr/qr_payload.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/money_format.dart';
import '../data/manager_repository.dart';

/// Manager catalogue: categories and product CRUD.
class ManagerCataloguePage extends StatefulWidget {
  const ManagerCataloguePage({super.key, required this.repository});

  final ManagerRepository? repository;

  @override
  State<ManagerCataloguePage> createState() => _ManagerCataloguePageState();
}

class _ManagerCataloguePageState extends State<ManagerCataloguePage> {
  final _search = TextEditingController();
  var _loading = true;
  var _busy = false;
  String? _error;
  var _categories = <ManagerCategory>[];
  var _products = <ManagerProduct>[];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({String? query}) async {
    final repository = widget.repository;
    if (repository == null) {
      setState(() {
        _loading = false;
        _error = 'Le catalogue manager n’est pas disponible.';
      });
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final categories = await repository.fetchCategories();
      final products = await repository.fetchProducts(query: query);
      if (!mounted) {
        return;
      }
      setState(() {
        _categories = categories;
        _products = products;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _error = 'Impossible de charger le catalogue.';
      });
    }
  }

  Future<void> _run(Future<void> Function() action, String success) async {
    if (_busy) {
      return;
    }
    setState(() => _busy = true);
    try {
      await action();
      await _load(query: _search.text);
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(success)));
      }
    } on ApiException catch (exception) {
      if (mounted) {
        final message = exception.code == 'DUPLICATE_BARCODE'
            ? 'Un produit avec ce code-barres existe déjà.'
            : exception.message;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(message),
              duration: const Duration(seconds: 5),
            ),
          );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(content: Text('L’opération a échoué. Vérifiez les données.')),
          );
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _editCategory([ManagerCategory? category]) async {
    final result = await showDialog<_CategoryFormResult>(
      context: context,
      builder: (context) => _CategoryFormDialog(category: category),
    );
    if (result == null) {
      return;
    }
    final repository = widget.repository;
    if (repository == null) {
      return;
    }
    if (category == null) {
      await _run(
        () => repository.createCategory(result.name, result.description),
        'Catégorie créée.',
      );
    } else {
      await _run(
        () => repository.updateCategory(category.id, result.name, result.description),
        'Catégorie mise à jour.',
      );
    }
  }

  Future<void> _deactivateCategory(ManagerCategory category) async {
    final repository = widget.repository;
    if (repository == null || !await _confirm('Désactiver ${category.name} ?')) {
      return;
    }
    await _run(
      () => repository.deactivateCategory(category.id),
      'Catégorie désactivée.',
    );
  }

  Future<void> _editProduct([ManagerProduct? product]) async {
    if (_categories.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Créez une catégorie avant un produit.')),
      );
      return;
    }
    final result = await showDialog<_ProductFormResult>(
      context: context,
      builder: (context) => _ProductFormDialog(
        product: product,
        categories: _categories.where((category) => category.active).toList(),
      ),
    );
    if (result == null) {
      return;
    }
    final repository = widget.repository;
    if (repository == null) {
      return;
    }
    if (product == null) {
      await _run(
        () => repository.createProduct(
          categoryId: result.categoryId,
          name: result.name,
          barcode: result.barcode,
          priceCents: result.priceCents,
          stockQuantity: result.stockQuantity,
        ),
        'Produit créé.',
      );
    } else {
      await _run(
        () => repository.updateProduct(
          id: product.id,
          categoryId: result.categoryId,
          name: result.name,
          barcode: result.barcode,
          priceCents: result.priceCents,
        ),
        'Produit mis à jour.',
      );
    }
  }

  Future<void> _deactivateProduct(ManagerProduct product) async {
    final repository = widget.repository;
    if (repository == null || !await _confirm('Désactiver ${product.name} ?')) {
      return;
    }
    await _run(
      () => repository.deactivateProduct(product.id),
      'Produit désactivé.',
    );
  }

  Future<void> _showProductQr(ManagerProduct product) async {
    final theme = Theme.of(context);
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Étiquette QR'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(product.name, style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            SyncPosQrCode(
              data: productQrPayload(product.barcode),
              semanticsLabel: 'QR code du produit ${product.name}',
              size: 188,
            ),
            const SizedBox(height: 12),
            SelectableText(
              product.barcode,
              style: context.syncText.barcode.copyWith(
                color: DesignTokens.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(formatMad(product.priceCents), style: context.syncText.priceTag),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }

  Future<bool> _confirm(String message) async {
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Confirmer'),
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Text('Annuler'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Text('Désactiver'),
              ),
            ],
          ),
        ) ??
        false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        PageHeader(
          title: 'Catalogue',
          description: 'Produits, catégories, prix et codes-barres.',
          actions: [
            FilledButton.icon(
              onPressed: _busy ? null : () => _editProduct(),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Nouveau produit'),
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _editCategory(),
              icon: const Icon(Icons.create_new_folder_outlined, size: 18),
              label: const Text('Nouvelle catégorie'),
            ),
          ],
        ),
        const SizedBox(height: DesignTokens.gridGap),
        SizedBox(
          height: 48,
          child: TextField(
            controller: _search,
            textInputAction: TextInputAction.search,
            onSubmitted: (value) => _load(query: value),
            decoration: InputDecoration(
              hintText: 'Rechercher un produit ou un code-barres',
              prefixIcon: const Icon(Icons.search, size: 20),
              suffixIcon: _search.text.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Effacer',
                      onPressed: () {
                        _search.clear();
                        _load();
                      },
                      icon: const Icon(Icons.close, size: 18),
                    ),
            ),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(
            _error!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: DesignTokens.statusDanger,
            ),
          ),
        ],
        const SizedBox(height: DesignTokens.gridGap),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SectionHeader(
                title: 'Catégories',
                subtitle: 'Les catégories inactives restent visibles ici',
              ),
              const SizedBox(height: 10),
              if (_categories.isEmpty)
                Text('Aucune catégorie.', style: theme.textTheme.bodySmall)
              else
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final category in _categories)
                      _CategoryChip(
                        category: category,
                        onEdit: () => _editCategory(category),
                        onDeactivate: category.active
                            ? () => _deactivateCategory(category)
                            : null,
                      ),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: DesignTokens.gridGap),
        Panel(
          padding: EdgeInsets.zero,
          child: _loading
              ? const Padding(
                  padding: EdgeInsets.all(28),
                  child: Center(
                    child: SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ),
                )
              : _products.isEmpty
                  ? const EmptyState(
                      icon: Icons.inventory_2_outlined,
                      title: 'Aucun produit',
                      message: 'Créez un produit pour commencer.',
                    )
                  : SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                        headingRowHeight: 42,
                        dataRowMinHeight: 52,
                        dataRowMaxHeight: 64,
                        columns: const [
                          DataColumn(label: Text('Produit')),
                          DataColumn(label: Text('Code-barres')),
                          DataColumn(label: Text('Prix')),
                          DataColumn(label: Text('Stock')),
                          DataColumn(label: Text('Actions')),
                        ],
                        rows: [
                          for (final product in _products)
                            DataRow(
                              cells: [
                                DataCell(
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(maxWidth: 260),
                                    child: Text(
                                      product.name,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                                DataCell(Text(product.barcode, style: context.syncText.barcode)),
                                DataCell(Text(formatMad(product.priceCents), style: context.syncText.priceTag)),
                                DataCell(Text('${product.stockQuantity}')),
                                DataCell(
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        tooltip: 'Afficher le QR code',
                                        onPressed: _busy ? null : () => _showProductQr(product),
                                        icon: const Icon(Icons.qr_code_2_outlined, size: 18),
                                      ),
                                      IconButton(
                                        tooltip: 'Modifier',
                                        onPressed: _busy ? null : () => _editProduct(product),
                                        icon: const Icon(Icons.edit_outlined, size: 18),
                                      ),
                                      IconButton(
                                        tooltip: 'Désactiver',
                                        onPressed: _busy ? null : () => _deactivateProduct(product),
                                        icon: const Icon(Icons.block, size: 18),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
        ),
      ],
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.category,
    required this.onEdit,
    required this.onDeactivate,
  });

  final ManagerCategory category;
  final VoidCallback onEdit;
  final VoidCallback? onDeactivate;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.only(left: 12, right: 2),
      decoration: BoxDecoration(
        color: category.active
            ? DesignTokens.bgSurfaceMuted
            : DesignTokens.bgCanvas,
        borderRadius: BorderRadius.circular(DesignTokens.radiusMd),
        border: Border.all(color: DesignTokens.borderSubtle),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            category.active ? category.name : '${category.name} · inactive',
            style: theme.textTheme.bodySmall?.copyWith(
              color: category.active
                  ? DesignTokens.textPrimary
                  : DesignTokens.textSecondary,
            ),
          ),
          IconButton(
            tooltip: 'Modifier',
            onPressed: onEdit,
            icon: const Icon(Icons.edit_outlined, size: 16),
            visualDensity: VisualDensity.compact,
          ),
          if (onDeactivate != null)
            IconButton(
              tooltip: 'Désactiver',
              onPressed: onDeactivate,
              icon: const Icon(Icons.close, size: 16),
              visualDensity: VisualDensity.compact,
            ),
        ],
      ),
    );
  }
}

class _CategoryFormResult {
  const _CategoryFormResult(this.name, this.description);

  final String name;
  final String? description;
}

class _CategoryFormDialog extends StatefulWidget {
  const _CategoryFormDialog({this.category});

  final ManagerCategory? category;

  @override
  State<_CategoryFormDialog> createState() => _CategoryFormDialogState();
}

class _CategoryFormDialogState extends State<_CategoryFormDialog> {
  late final _name = TextEditingController(text: widget.category?.name ?? '');
  late final _description =
      TextEditingController(text: widget.category?.description ?? '');

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.category == null ? 'Nouvelle catégorie' : 'Modifier la catégorie'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Nom'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _description,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Description'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          onPressed: () {
            final name = _name.text.trim();
            if (name.isEmpty) {
              return;
            }
            Navigator.of(context).pop(
              _CategoryFormResult(
                name,
                _description.text.trim().isEmpty ? null : _description.text.trim(),
              ),
            );
          },
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

class _ProductFormResult {
  const _ProductFormResult({
    required this.categoryId,
    required this.name,
    required this.barcode,
    required this.priceCents,
    required this.stockQuantity,
  });

  final int categoryId;
  final String name;
  final String barcode;
  final int priceCents;
  final int stockQuantity;
}

class _ProductFormDialog extends StatefulWidget {
  const _ProductFormDialog({required this.categories, this.product});

  final List<ManagerCategory> categories;
  final ManagerProduct? product;

  @override
  State<_ProductFormDialog> createState() => _ProductFormDialogState();
}

class _ProductFormDialogState extends State<_ProductFormDialog> {
  late int _categoryId = widget.product?.categoryId ?? widget.categories.first.id;
  late final _name = TextEditingController(text: widget.product?.name ?? '');
  late final _barcode = TextEditingController(text: widget.product?.barcode ?? '');
  late final _price = TextEditingController(
    text: widget.product == null
        ? ''
        : formatMad(widget.product!.priceCents).replaceAll(' MAD', ''),
  );
  late final _stock = TextEditingController(
    text: widget.product == null ? '' : '${widget.product!.stockQuantity}',
  );
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _barcode.dispose();
    _price.dispose();
    _stock.dispose();
    super.dispose();
  }

  /// Mirrors the backend BarcodeValidator: 8-13 digits, EAN-13 checksum for 13 digits.
  static bool _isValidBarcode(String barcode) {
    if (!RegExp(r'^[0-9]{8,13}$').hasMatch(barcode)) {
      return false;
    }
    if (barcode.length != 13) {
      return true;
    }
    var sum = 0;
    for (var index = 0; index < 12; index++) {
      final digit = barcode.codeUnitAt(index) - 0x30;
      sum += index.isEven ? digit : digit * 3;
    }
    final expected = (10 - (sum % 10)) % 10;
    return expected == barcode.codeUnitAt(12) - 0x30;
  }

  void _save() {
    final name = _name.text.trim();
    final barcode = _barcode.text.trim();
    final price = parseMadToCents(_price.text);
    final stock = int.tryParse(_stock.text.trim());
    if (name.isEmpty || barcode.isEmpty || price == null) {
      setState(() => _error = 'Renseignez le nom, le code-barres et un prix valide.');
      return;
    }
    if (!_isValidBarcode(barcode)) {
      setState(
        () => _error =
            'Code-barres invalide : 8 à 13 chiffres (clé EAN-13 valide pour 13 chiffres).',
      );
      return;
    }
    if (widget.product == null && (stock == null || stock < 0)) {
      setState(() => _error = 'Le stock initial doit être un entier positif.');
      return;
    }
    Navigator.of(context).pop(
      _ProductFormResult(
        categoryId: _categoryId,
        name: name,
        barcode: barcode,
        priceCents: price,
        stockQuantity: stock ?? 0,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.product == null ? 'Nouveau produit' : 'Modifier le produit'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<int>(
                initialValue: _categoryId,
                decoration: const InputDecoration(labelText: 'Catégorie'),
                items: [
                  for (final category in widget.categories)
                    DropdownMenuItem(value: category.id, child: Text(category.name)),
                ],
                onChanged: (value) => setState(() => _categoryId = value ?? _categoryId),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _name,
                autofocus: true,
                decoration: const InputDecoration(labelText: 'Nom'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _barcode,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Code-barres EAN'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _price,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Prix', suffixText: 'MAD'),
              ),
              if (widget.product == null) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: _stock,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Stock initial'),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(
                  _error!,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: DesignTokens.statusDanger,
                      ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(onPressed: _save, child: const Text('Enregistrer')),
      ],
    );
  }
}
