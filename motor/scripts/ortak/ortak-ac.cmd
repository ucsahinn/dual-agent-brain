@echo off
setlocal DisableDelayedExpansion
rem Yollar ortamdaki Unicode degerlerdir. CALL kullanma, yuzde isaretlerini yeniden genisletir.
if defined BEYIN_ORTAK_IC goto calistir
rem CALL olmadan codex.cmd buraya geri donmez: ic pencere islemi calistirir, dis adim hatayi gosterir.
set "BEYIN_ORTAK_IC=1"
"%SystemRoot%\System32\cmd.exe" /d /v:off /c .\ortak-ac.cmd
set "BEYIN_ORTAK_KOD=%errorlevel%"
rem 'if errorlevel 1' cokme kodunu (negatif) basari sayar.
if "%BEYIN_ORTAK_KOD%"=="0" exit /b 0
echo.
echo Codex hata ile kapandi (kod %BEYIN_ORTAK_KOD%). Yukaridaki iletiyi oku, sonra bir tusa bas.
pause >nul
exit /b %BEYIN_ORTAK_KOD%

:calistir
if not defined BEYIN_ORTAK_CLI exit /b 1
if not defined BEYIN_ORTAK_PROJE exit /b 1
cd /d "%BEYIN_ORTAK_PROJE%" || exit /b 1
rem -C olmadan uzak oturum servisin dizininde baslar.
"%BEYIN_ORTAK_CLI%" --remote %BEYIN_ORTAK_URL% --remote-auth-token-env BEYIN_ORTAK_TOKEN%BEYIN_ORTAK_EK% -C "%BEYIN_ORTAK_PROJE%"
