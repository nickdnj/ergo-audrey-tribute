@echo off
rem Hardware probe: runs instead of GEOS when it is on D:. Results go to D:\PROBE.LOG.
cls
echo.
echo  AUDREY HARDWARE PROBE
echo.
echo  Press each button ONCE, about 2 seconds apart, in this order:
echo.
echo    1. Mail          2. Browser       3. Address      4. Calendar
echo    5. Setup         6. Knob (push)   7. Knob turn right, one click
echo    8. Knob turn left, one click      9. Volume +    10. Volume -
echo   11. Sleep (last; if the screen goes dark, press Sleep again)
echo.
echo  Start within 20 seconds. The probe moves on 20 seconds after
echo  your last press. Then a color test shows for 5 seconds.
echo  When the Mail light flashes, it is finished: power off and
echo  bring the card back to the Mac.
echo ---- probe >> D:\PROBE.LOG
echo ---- KEYTEST: Mail Browser Address Calendar Setup Knob KnobR KnobL Vol+ Vol- Sleep >> D:\PROBE.LOG
\KEYTEST >> D:\PROBE.LOG
echo ---- BUTTONS /S >> D:\PROBE.LOG
\BUTTONS /S >> D:\PROBE.LOG
echo ---- VESAINFO >> D:\PROBE.LOG
D:\VESAINFO >> D:\PROBE.LOG
echo ---- done >> D:\PROBE.LOG
\LED MAIL FLASH
echo.
echo  Probe finished. Power off and bring the card back to the Mac.
