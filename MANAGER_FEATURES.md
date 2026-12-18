# Fonctionnalités ajoutées à SyncPOS

Cette note décrit les trois ajouts récents à SyncPOS : **Historique des ventes**, **Réassort intelligent** et **Santé & continuité**. Ils réutilisent les API et les services locaux déjà présents.

## Historique des ventes

### Accès

Ouvrir l’onglet **Ventes** dans l’espace caissier.

### Fonctionnement

L’historique affiche les **500 ventes locales les plus récentes**, y compris hors ligne. Les filtres permettent d’isoler les ventes en attente, synchronisées, en échec ou annulées. La recherche accepte une référence de vente ou un mode de paiement.

Ouvrir une vente pour consulter son reçu : référence complète, QR code, date, mode de paiement, articles, remises, total encaissé et éventuel dernier message d’erreur. La référence peut être copiée depuis le reçu.

Les données proviennent de la base locale; l’écran n’a pas besoin d’une connexion au backend. Les statuts reflètent le suivi local de synchronisation. L’historique ne modifie pas une vente et ne relance pas les ventes en échec.

## Réassort intelligent

### Accès

Ouvrir **Réassort** dans le menu manager, ou sélectionner **Réassort intelligent** dans les raccourcis du tableau de bord.

### Fonctionnement

L’écran charge le rapport de stock et les ventes regroupées par produit. Les paramètres permettent de choisir une période historique de **30, 60 ou 90 jours** et une couverture cible de **7, 14 ou 30 jours**.

Pour chaque produit actif, la page estime la cadence quotidienne à partir du chiffre d’affaires brut et du prix actuel :

```text
unités estimées par jour = chiffre d’affaires brut / prix actuel / jours analysés
jours de couverture      = stock disponible / unités estimées par jour
quantité à commander     = max(0, plafond(cadence × couverture cible) − stock disponible)
```

Les produits avec une suggestion positive sont présentés en priorité selon leur couverture estimée. Le bouton **Copier la commande** place les lignes de commande proposées dans le presse-papiers.

### Précautions et limites

- Les rapports existants regroupent les ventes par nom de produit et fournissent le chiffre d’affaires, pas les quantités vendues. La cadence affichée est donc une estimation obtenue avec le prix actuel.
- Les noms sont comparés après suppression des espaces de bord et sans distinction de casse. Les noms en double sont signalés et exclus du calcul pour éviter d’attribuer le même chiffre d’affaires à plusieurs articles.
- Les produits sans ventes récentes, ou dont le prix est nul, ne reçoivent pas de quantité recommandée.
- Cette fonction est consultative : elle ne modifie ni le stock ni le catalogue et ne crée pas de commande fournisseur.

## Santé & continuité

### Accès

Depuis le tableau de bord manager, ouvrir **Santé & continuité** dans les raccourcis. La page s’ouvre séparément et conserve un retour vers le tableau de bord.

### Diagnostic

À l’ouverture ou après avoir sélectionné **Vérifier maintenant**, l’écran réalise deux contrôles :

1. **Backend** : interroge le rapport de stock avec un délai maximal de huit secondes. En cas de réponse valide, il affiche la latence et le nombre de produits renvoyés.
2. **Base locale et file de synchronisation** : lit les nombres de ventes en attente et en échec, puis les entrées de la file locale. La file est cohérente si son nombre d’entrées est égal au total des ventes en attente et en échec.

Une erreur de lecture locale ou une différence entre ces nombres place le contrôle en état d’attention. Les nombres ne sont pas affichés comme des zéros lorsque la base est inaccessible.

### Actions et données partagées

- **Tenter la synchronisation** appelle le service de synchronisation existant pour traiter les ventes en attente. Le service respecte les délais de nouvelle tentative déjà configurés.
- Les ventes en échec ne sont ni réessayées automatiquement ni annulées depuis cette page. Elles doivent être examinées dans la section **Synchronisation**.
- **Copier le diagnostic** copie l’heure, l’URL de l’API expurgée de ses identifiants éventuels, l’identifiant de la caisse, l’état des contrôles, la latence et les compteurs de file.
- Le diagnostic ne contient ni jeton de session ni détail de vente. Il peut être transmis à une personne chargée du support.

## Fichiers concernés

| Fichier | Rôle |
| --- | --- |
| `app/lib/features/manager/domain/replenishment_plan.dart` | Calcul des cadences, couvertures et quantités proposées |
| `app/lib/features/manager/presentation/replenishment_page.dart` | Écran de réassort et copie de la proposition |
| `app/lib/features/manager/presentation/continuity_page.dart` | Contrôles de disponibilité, état local et diagnostic partageable |
| `app/lib/features/manager/presentation/manager_home_page.dart` | Raccourcis et accès manager aux nouveaux écrans |

Ces ajouts ne changent pas le schéma de base de données ni les endpoints du backend. L’action de synchronisation réutilise `BatchSyncService` et les contrôles de vente locaux existants.

## Vérification

- `flutter analyze` : aucune erreur ni alerte d’analyse.
- `flutter test` : tous les tests passent, y compris les tests de l’historique et du reçu QR.
- `flutter build web --release` : build réussi. Flutter a affiché un avertissement concernant la police Cupertino, sans bloquer le build.
- Vérification de patch : `git diff --check` est propre.

Ces vérifications ont été exécutées avec Flutter 3.47.7 et Dart 3.13.5, versions compatibles avec la contrainte SDK du projet.
