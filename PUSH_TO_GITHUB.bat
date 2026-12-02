@echo off
REM ============================================================
REM PUSH TO GITHUB - Double-cliquez pour exécuter
REM ============================================================

cd /d "C:\Users\djalal\Documents\li\CaudyComping"

echo Config git...
git config user.name "Caudylab"
git config user.email "caudylab@gmail.com"

echo Status...
git status

echo Ajout remote GitHub...
git remote add origin https://github.com/CaudyLab/CaudyComping

echo Renommage branche en main...
git branch -M main

echo.
echo ============================================================
echo PUSH VERS GITHUB - Entrez votre token quand demandé
echo (username: Caudylab, password: VOTRE_PERSONAL_ACCESS_TOKEN)
echo ============================================================
echo.

git push -u origin main

echo.
echo ============================================================
echo SI ÇA MARCHE : Prochaines étapes
echo ============================================================
echo 1. Allez sur: https://github.com/CaudyLab/CaudyComping/settings/secrets/actions
echo 2. Secret: APPLE_TEAM_ID = votre Team ID Apple Developer
echo 3. Editez ios\ExportOptions.plist - remplacez YOUR_TEAM_ID_HERE
echo 4. git add ios\ExportOptions.plist
echo 5. git commit -m "Configure Apple Team ID"
echo 6. git push
echo 7. git tag v1.0.0
echo 8. git push origin v1.0.0
echo ============================================================

pause