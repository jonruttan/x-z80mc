; # x-z80mc -- the Z80 Membership Card on x-lang
;
; ## z80mc/base.x -- everything the bundle provides, in one import
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)

(import x/sys/opts)
(import x/sys/posix)
(import z80mc/telnet telnet-hello telnet-read telnet-escape)
(import z80mc/ring ring-make ring-count ring-put! ring-kept)
(import z80mc/page page-text)
(import z80mc/follow follow-window follow-unmark follow-tally follow-judge follow-next)
(import z80mc/bridge bridge-run bridge-frame-head bridge-status)
(import z80mc/machine machine-make machine-rom machine-card machine-card-save machine-card-dirty? machine-sio? machine-bank machine-reset! machine-jit! machine-run! machine-send! machine-send-wire! machine-send-serial! machine-sending machine-take! machine-take-serial! machine-press! machine-key-down? machine-tick machine-hz machine-reg machine-read machine-display)
(import z80mc/card card-make card-name card-file card-write)
(import z80mc/console console-open console-close console-terminal? console-drain! console-feed!)
(import z80mc/panel panel-make panel-draw! panel-key-at panel-width panel-height)
(import z80mc/screen screen-make screen-feed! screen-draw! screen-touch! screen-key screen-width screen-height screen-cols screen-rows)
(import z80mc/window window-front window-open window-close window-feed! window-turn!)
(import z80mc/emulate emulate-run)
(import z80mc/cli z80mc-main z80mc-options z80mc-settings z80mc-emulator-settings z80mc-version)
