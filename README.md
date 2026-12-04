# Caudy Comping

Application Flutter Android / iOS pour préparer et garder la trace de ses sorties
en camping, bivouac et off-road. Tout fonctionne **hors-ligne** : les données
restent sur le téléphone.

## Fonctionnalités

- **Accueil** : page principale illustrée par la photo d'ouverture, avec accès
  rapide aux spots, itinéraires, recettes et achats.
- **Connexion locale** : profil protégé par mot de passe (haché SHA-256 salé),
  aucun serveur ; possibilité de continuer sans compte et de réinitialiser le
  profil si le mot de passe est oublié.
- **Spots** : enregistrer un lieu (camping, bivouac, bon spot, point d'eau,
  panorama, feu/repas, autre) avec nom, note et position GPS.
- **Photos** : prendre une photo ou en importer plusieurs depuis la galerie
  pour chaque spot.
- **Itinéraires GPS** : démarrer/arrêter un suivi, chaque session crée un
  **nouvel** itinéraire (aucun écrasement).
- **Planification de trajet** : placer des étapes sur la carte et laisser le
  tracé suivre le réseau selon le mode choisi (piéton, vélo, routier) ; l'off-road
  et le mode libre relient les étapes en ligne directe. Distance et durée
  estimée sont calculées automatiquement.
- **Off-road** : type de circuit dédié (randonnée, off-road/4x4, route/moto,
  vélo, autre).
- **Recettes camping** : recette avec photos, durée, nombre de personnes et
  liste de produits nécessaires à cocher avant le départ.
- **Accessoires camping** : liste de matériel à acheter, budget estimé,
  catégories et liens vers les pages d'achat.
- **Carte plan / satellite** : spots, lieux visités et tracés des itinéraires,
  avec fond OpenStreetMap ou imagerie satellite Esri.
- **Favoris, recherche et filtres** par catégorie.

## Stack technique

- Flutter 3.47 / Dart 3.13
- `flutter_map` + OpenStreetMap / Esri World Imagery (aucune clé API)
- `geolocator` (GPS et permissions)
- Routage OSRM public FOSSGIS pour les modes piéton, vélo et routier
- `sqflite` (base locale SQLite, version 2)
- `image_picker` + stockage privé des photos
- `crypto` (condensat du mot de passe local)
- `url_launcher` (liens d'achat des accessoires)
- `provider` (état applicatif)

## Lancer le projet

```powershell
flutter pub get
flutter run
```

## Construire l'IPA (depuis Windows)

Le dépôt contient un workflow GitHub Actions qui compile un **IPA non signé**
sur un runner macOS :

```powershell
gh workflow run ios-build.yml --ref main
gh run list --workflow=ios-build.yml
gh run watch <RUN_ID>
gh run download <RUN_ID> -n caudy-comping-ios -D dist
```

Puis signer et installer l'IPA sur l'iPhone avec **MobAI** ou **Sideloadly**
(Apple ID requis). L'IPA non signé ne s'installe pas directement.

Pour un build signé en local avec `builder` :

```powershell
builder auth github
builder init
builder ios build
builder mobai ping
builder dev flutter --ipa "<chemin-absolu>\dist\caudy-comping-ios.ipa"
```

## Limites connues (MVP)

- Le suivi GPS fonctionne lorsque l'application est ouverte. Un service
  d'arrière-plan dédié pourra être ajouté ensuite (`flutter_background_service`
  ou foreground service Android).
- Les tuiles OpenStreetMap, la vue satellite et le calcul d'itinéraire
  nécessitent une connexion réseau ; le cache hors-ligne des cartes n'est pas
  encore activé. Si le routage échoue, les étapes sont reliées en ligne directe
  pour rester utilisables.
