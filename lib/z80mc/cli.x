; # x-z80mc -- the Z80 Membership Card on the network, on x-lang
;
; ## z80mc/cli.x -- the command line
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; The options, declared once to the platform's Opts, which parses them and
; prints the help.  Only the device has no default: the bridge listens on
; this machine alone until -l names another of its addresses.

(module z80mc/cli)

(import x/sys/opts)
(import x/sys/posix)
(import z80mc/bridge bridge-run)

(def z80mc-version "0.1.0")

(def z80mc-options
  (Opts declare "x -l z80mc --" "-D DEVICE [OPTIONS]"
    "Put a Z80 Membership Card's serial console on the network: a page that shows its output to anyone, and one telnet console that can type.\nBoth listen on one address of this machine; put the page behind a proxy to publish it, and keep the console's port private."
    (list (Opts arg "-D" "--device" "PATH" "The serial device the card is on")
          (Opts arg "-b" "--baud" "RATE" "The card's baud rate (9600)")
          (Opts arg "-l" "--listen" "ADDRESS" "The address to listen on, a dotted quad (127.0.0.1)")
          (Opts arg "-w" "--web-port" "PORT" "The watchers' page (8080)")
          (Opts arg "-c" "--console-port" "PORT" "The telnet console (2323)")
          (Opts arg "-k" "--keep" "BYTES" "How much output a new watcher is shown (16384)")
          (Opts flag "-V" "--version" "Print the version and exit")
          (Opts flag "-h" "--help" "Print this help and exit"))
    (pair (lit help) #f)))

(def %say (fn (_ fd text) (Sys fd-write fd text)))
(def %to-int (fn (_ s) (guard (e ()) ((prim-ref (lit convert) (lit to)) s (Type named INTEGER) 10))))

; A number option's value: the default when absent, nil when not a number.
(def %number (fn (_ o name default) (if (null? (Opts value o name)) default (%to-int (Opts value o name)))))

; The options as bridge-run takes them, or (error . TEXT).
(def z80mc-settings
  (fn (_ o)
    (def bad (fn (_ text) (list (pair (lit error) text))))
    (def baud (%number o "-b" 9600))
    (def web (%number o "-w" 8080))
    (def con (%number o "-c" 2323))
    (def keep (%number o "-k" 16384))
    (def port? (fn (_ p) (if (null? p) #f (and (>= p 0) (<= p 65535)))))
    (match
      ((null? (Opts value o "-D")) (bad "-D names the serial device the card is on"))
      ((if (null? baud) #t (< baud 1)) (bad "-b takes a baud rate"))
      ((not (port? web)) (bad "-w takes a port, 0 to 65535"))
      ((not (port? con)) (bad "-c takes a port, 0 to 65535"))
      ((if (null? keep) #t (< keep 1)) (bad "-k takes a number of bytes, 1 or more"))
      (#t (list (pair (lit device) (Opts value o "-D")) (pair (lit baud) baud)
                (pair (lit host) (Opts value o "-l" "127.0.0.1"))
                (pair (lit web-port) web) (pair (lit console-port) con) (pair (lit keep) keep))))))

(def z80mc-main
  (fn (_ args)
    (def o (Opts parse z80mc-options args))
    (match
      ((not (null? (Opts unknown o)))
        (do (%say 2 (Str8 append "x-z80mc: no such option: " (Opts unknown o) "\n" (Opts usage z80mc-options))) 2))
      ((Opts on? o "-h") (do (%say 1 (Opts usage z80mc-options)) 0))
      ((Opts on? o "-V") (do (%say 1 (Str8 append "x-z80mc " z80mc-version "\n")) 0))
      ((not (null? (Opts operands o)))
        (do (%say 2 (Str8 append "x-z80mc: takes no operands\n" (Opts usage z80mc-options))) 2))
      (#t (let ((s (z80mc-settings o)))
            (if (not (null? (Assoc entry (lit error) s)))
              (do (%say 2 (Str8 append "x-z80mc: " (Assoc get (lit error) s) "\n")) 2)
              (bridge-run s)))))))

(provide z80mc/cli z80mc-main z80mc-options z80mc-settings z80mc-version)
