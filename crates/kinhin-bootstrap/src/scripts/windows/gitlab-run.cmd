@echo off
rem The images have Windows PowerShell; the runner would look for the newer one.
gitlab-runner.exe run-single --description "{{name}}" --executor shell --shell powershell --builds-dir "%CD%\builds" --cache-dir "%CD%\cache" --max-builds 1
set status=%ERRORLEVEL%
powershell -NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File deregister.ps1
exit /b %status%
