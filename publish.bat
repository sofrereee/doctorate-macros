@echo off
rem Publishes an update to everyone: rebuilds manifest.json, commits and pushes to GitHub.
cd /d "%~dp0"
where git >nul 2>nul || (echo Install Git first: https://git-scm.com & pause & exit /b 1)
set /p V=New version number, higher than the last one (for example 0.16.1): 
node tools\make-manifest.js %V% || (pause & exit /b 1)
git rm -r -q --cached --ignore-unmatch engine/engine.log engine/status.json engine/detect.json engine/MacroClient.ini engine/MacroClient.log >nul 2>nul
git add -A
git commit -m "Update %V%"
git push || (echo Push failed. Check you are signed in to GitHub. & pause & exit /b 1)
echo.
echo Published %V%. Apps will offer it within a few minutes.
pause
