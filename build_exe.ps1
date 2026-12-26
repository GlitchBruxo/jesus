$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r requirements.txt
.\.venv\Scripts\pyinstaller.exe --onefile --noconsole --name GuardianMaster --paths src src\main.py
Copy-Item install.ps1, install.bat dist
