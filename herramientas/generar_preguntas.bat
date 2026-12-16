@echo off
REM Doble clic: regenera src\parte2\datos_preguntas_pkg.vhd a partir de preguntas.csv y preguntas_j2.csv
cd /d "%~dp0.."
python herramientas\generar_preguntas.py
pause
