; # x-z80mc -- the Z80 Membership Card on the network, on x-lang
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
(import z80mc/cli z80mc-main z80mc-options z80mc-settings z80mc-version)
