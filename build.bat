@echo off
cd /d "%~dp0"
where node >nul 2>nul || (echo Install Node.js first: https://nodejs.org & pause & exit /b 1)
call npm install || (pause & exit /b 1)

rem Fix reported vulnerabilities. A backup of package.json is kept in case --force changes versions and breaks the build.
copy /y package.json package.json.bak >nul
call npm audit fix --force || echo npm audit fix finished with warnings, continuing.

call npm run ahk || (pause & exit /b 1)
call npm run dist || (echo. & echo The build failed. If it started after the audit fix, restore package.json.bak over package.json, delete node_modules, and run this again. & pause & exit /b 1)
echo.
echo Done. Your installer is in the dist folder.
explorer dist
pause
