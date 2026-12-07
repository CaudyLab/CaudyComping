# Compétences de Caudy Comping

## Fonctionnalités Principales
- **Outdoor & Camping**: Gestion des spots (camping, bivouac, panorama, points d'eau, feu) avec photos et géolocalisation.
- **Itinéraires**: Suivi GPS en temps réel (randonnée, off-road, route, vélo), calcul de distance, durée et tracé des parcours.
- **Vie au Camping**: Gestion des recettes de cuisine outdoor et inventaire des accessoires.
- **Cartographie**: Carte interactive (FlutterMap) avec intégration de la position, vue satellite et modes de transport.
- **Dashboard**: Vue unifiée pour le suivi des activités et la planification.

## Authentification
- Connexion locale sécurisée pour la gestion des profils utilisateur.

## CI/CD (Automatisation des Builds)
- **GitHub Actions**: Pipeline d'intégration continue déclenché par les tags `v*`.
- **iOS**: Génération automatique d'un artefact `.zip` (application iOS) via runner macOS (nécessite Xcode).
- **Android**: Génération automatique d'APK et App Bundle (AAB) via runner Ubuntu.
- **Releases**: Création automatique d'une Release GitHub avec les fichiers compilés.