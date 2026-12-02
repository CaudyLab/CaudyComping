# ============================================================
# PUSH TO GITHUB - Exécutez CE fichier dans PowerShell
# ============================================================
#
# 1. Ouvrez PowerShell (pas en admin, normal)
# 2. Copiez-collez cette ligne et Entrée :
#    cd "C:\Users\djalal\Documents\li\CaudyComping"
# 3. Ensuite copiez-collez TOUT LE RESTE ci-dessous et Entrée
# ============================================================

cd "C:\Users\djalal\Documents\li\CaudyComping"

# Config git (déjà fait dans le repo local, mais au cas où)
git config user.name "Caudylab"
git config user.email "caudylab@gmail.com"

# Vérifier le status
git status

# Corriger le remote (déjà existant, on force HTTPS)
git remote set-url origin https://github.com/CaudyLab/CaudyComping

# Renommer branche en main
git branch -M main

# POUSSER VERS GITHUB (va demander vos identifiants)
# Username: Caudylab
# Password: votre Personal Access Token (github_pat_... ou ghp_...)
git push -u origin main

# ============================================================
# APRÈS LE PUSH RÉUSSI :
# ============================================================
# 1. Allez sur https://github.com/CaudyLab/CaudyComping/settings/secrets/actions
# 2. Ajoutez un secret : APPLE_TEAM_ID = votre Team ID Apple Developer
# 3. Éditez ios/ExportOptions.plist et remplacez YOUR_TEAM_ID_HERE par votre Team ID
# 4. Commit + push :
#    git add ios/ExportOptions.plist
#    git commit -m "Configure Apple Team ID"
#    git push
# 5. Créez un tag pour déclencher le build :
#    git tag v1.0.0
#    git push origin v1.0.0
# ============================================================