@echo off
setlocal DisableDelayedExpansion
rem Yollar ortamdaki Unicode degerlerdir. CALL kullanma, yuzde isaretlerini yeniden genisletir.
if not defined BEYIN_ORTAK_CLI exit /b 1
if not defined BEYIN_ORTAK_PROJE exit /b 1
cd /d "%BEYIN_ORTAK_PROJE%" || exit /b 1
rem -C olmadan uzak oturum servisin dizininde baslar.
"%BEYIN_ORTAK_CLI%" --remote %BEYIN_ORTAK_URL% --remote-auth-token-env BEYIN_ORTAK_TOKEN%BEYIN_ORTAK_EK% -C "%BEYIN_ORTAK_PROJE%"
