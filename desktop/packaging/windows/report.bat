@echo off
chcp 65001 >nul
cd /d "%~dp0"
del zoomies-report.txt 2>nul
echo Проверка идёт 10 минут. Это окно не закрывайте.
start "" /wait zoomies.exe --report
if exist zoomies-report.txt echo Готово. Пришлите файл zoomies-report.txt из этой папки.
if not exist zoomies-report.txt echo Отчёт не создан. Напишите об этом.
pause
