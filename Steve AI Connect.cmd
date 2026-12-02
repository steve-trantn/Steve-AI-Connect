@echo off
rem Mo giao dien Steve AI MCP Connect
start "" powershell -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -STA -File "%~dp0app\SteveCADConnect.ps1"
