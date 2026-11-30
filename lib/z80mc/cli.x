; # x-z80mc -- the Z80 Membership Card on x-lang
;
; ## z80mc/cli.x -- the command line
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; The options, declared once to the platform's Opts, which parses them and
; prints the help.  A card is real or emulated: -D names the serial device
; a real one is on, and the bridge puts its console on the network
; (z80mc/bridge); a firmware file, the one operand, runs an emulated one
; in this process (z80mc/emulate).  -m makes a card image instead of
; running anything (z80mc/card).  The bridge listens on this machine alone
; until -l names another of its addresses.

(module z80mc/cli)

(import x/sys/opts)
(import x/sys/posix)
(import z80mc/bridge bridge-run)
(import z80mc/emulate emulate-run)
(import z80mc/card card-write)

(def z80mc-version "0.4.1")

(def z80mc-options
  (Opts declare "x -l z80mc --" "-D DEVICE [OPTIONS] | [OPTIONS] FIRMWARE | -m IMAGE FILE..."
    "A Z80 Membership Card, real or emulated.\nWith -D, a real card's serial console on the network: a page that shows its output to anyone, and one telnet console that can type.  Both listen on one address of this machine; put the page behind a proxy to publish it, and keep the console's port private.\nWith FIRMWARE, an Intel HEX file or 32K of bytes, an emulated card: its console is this terminal, or standard input and output.  Ctrl-P then q quits; Ctrl-P then 0 to 9 or a to f presses that key, and Ctrl-P Ctrl-R resets."
    (list (Opts arg "-D" "--device" "PATH" "The serial device a real card is on")
          (Opts arg "-b" "--baud" "RATE[,RATE...]" "The card's baud rates: the one to start at, then any others it uses, which the bridge follows a real card to; an emulated card's line runs at the first (9600)")
          (Opts arg "-l" "--listen" "ADDRESS" "The address to listen on, a dotted quad (127.0.0.1)")
          (Opts arg "-w" "--web-port" "PORT" "A real card: the watchers' page (8080)")
          (Opts arg "-c" "--console-port" "PORT" "A real card: the telnet console (2323)")
          (Opts arg "-k" "--keep" "BYTES" "A real card: how much output a new watcher is shown (16384)")
          (Opts arg "-C" "--hz" "HZ" "An emulated card: the processor's clock, in states a second (4000000)")
          (Opts arg "-T" "--run-ms" "MS" "An emulated card: stop after this much of the machine's time, in thousandths of a second")
          (Opts arg "-s" "--sd" "IMAGE" "An emulated card: fit the SIO board with this card in its slot, a FAT16 card's image, written back when the run ends if it was changed")
          (Opts flag "-S" "--sio" "An emulated card: fit the SIO board with no card in its slot")
          (Opts flag "-r" "--read-only" "An emulated card: leave the card's image file as it is, whatever is written to the card")
          (Opts arg "-a" "--after" "TEXT" "An emulated card: read no input until the machine has sent TEXT, as a> once CP/M is up; the firmware takes a key typed sooner as an answer to its own prompts")
          (Opts flag "-z" "--turbo" "An emulated card: run as fast as the host does, not at the machine's own speed")
          (Opts flag "-W" "--wire" "An emulated card: input reaches the UART at the line's rate, as from a real sender, and a byte read too late is lost to the next, as on the 8250; without it input waits for the firmware, as a patient typist does")
          (Opts flag "-P" "--panel" "An emulated card: show the front panel and a terminal on the serial line in a window, SDL's, or a browser tab's where there is no SDL3")
          (Opts flag "-B" "--browser" "An emulated card: show the panel and the terminal in a browser tab; the page's address is printed")
          (Opts arg "-H" "--hold" "MS" "An emulated card: how long a pressed key is held, in thousandths of a second (300)")
          (Opts arg "-m" "--make-card" "IMAGE" "Make a card instead of running one: a 32 MB FAT16 card's image, holding the files named as operands")
          (Opts flag "-V" "--version" "Print the version and exit")
          (Opts flag "-h" "--help" "Print this help and exit"))
    (pair (lit help) #f)))

(def %say (fn (_ fd text) (Sys fd-write fd text)))
(def %to-int (fn (_ s) (guard (e ()) ((prim-ref (lit convert) (lit to)) s (Type named INTEGER) 10))))

(def %number (fn (_ o name default) (if (null? (Opts value o name)) default (%to-int (Opts value o name)))))

(def %rates-of
  (fn (_ text)
    (def n (Str8 length text))
    (let go ((i 0) (start 0) (acc ()))
      (if (if (< i n) (str=? (Str8 sub i 1 text) ",") #t)
        (let ((rate (if (= i start) () (%to-int (Str8 sub start (- i start) text)))))
          (match
            ((if (null? rate) #t (< rate 1)) ())
            ((>= i n) (let back ((a (pair rate acc)) (out ())) (if (null? a) out (back (rest a) (pair (first a) out)))))
            (#t (go (+ i 1) (+ i 1) (pair rate acc)))))
        (go (+ i 1) start acc)))))

(def %bauds (fn (_ o) (if (null? (Opts value o "-b")) (list 9600) (%rates-of (Opts value o "-b")))))

; A real card's settings: the bridge's.
(def z80mc-settings
  (fn (_ o)
    (def bad (fn (_ text) (list (pair (lit error) text))))
    (def bauds (%bauds o))
    (def web (%number o "-w" 8080))
    (def con (%number o "-c" 2323))
    (def keep (%number o "-k" 16384))
    (def port? (fn (_ p) (if (null? p) #f (and (>= p 0) (<= p 65535)))))
    (match
      ((null? (Opts value o "-D")) (bad "-D names the serial device the card is on"))
      ((null? bauds) (bad "-b takes baud rates, as 9600 or 9600,57600"))
      ((not (port? web)) (bad "-w takes a port, 0 to 65535"))
      ((not (port? con)) (bad "-c takes a port, 0 to 65535"))
      ((if (null? keep) #t (< keep 1)) (bad "-k takes a number of bytes, 1 or more"))
      (#t (list (pair (lit device) (Opts value o "-D")) (pair (lit bauds) bauds)
                (pair (lit host) (Opts value o "-l" "127.0.0.1"))
                (pair (lit web-port) web) (pair (lit console-port) con) (pair (lit keep) keep))))))

; An emulated card's settings: its firmware, the one operand, and how it
; is run.  The key hold is kept in the machine's states.
(def z80mc-emulator-settings
  (fn (_ o)
    (def bad (fn (_ text) (list (pair (lit error) text))))
    (def hz (%number o "-C" 4000000))
    (def bauds (%bauds o))
    (def ms (%number o "-T" 0))
    (def hold (%number o "-H" 300))
    (def words (Opts operands o))
    (match
      ((null? words) (bad "the firmware is needed: Intel HEX or 32768 bytes, as ZMCV15.HEX"))
      ((not (null? (rest words))) (bad "takes one firmware file"))
      ((if (null? hz) #t (< hz 1000)) (bad "-C takes a clock in states a second, 1000 or more"))
      ((null? bauds) (bad "-b takes baud rates, as 9600 or 9600,57600"))
      ((if (null? ms) #t (< ms 0)) (bad "-T takes a time in thousandths of a second"))
      ((if (null? hold) #t (< hold 1)) (bad "-H takes a time in thousandths of a second, 1 or more"))
      (#t (list (pair (lit rom) (first words)) (pair (lit hz) hz) (pair (lit baud) (first bauds))
                (pair (lit run-ms) ms) (pair (lit turbo) (Opts on? o "-z"))
                (pair (lit after) (Opts value o "-a"))
                (pair (lit sd) (Opts value o "-s"))
                (pair (lit sio) (if (Opts on? o "-S") #t (not (null? (Opts value o "-s")))))
                (pair (lit read-only) (Opts on? o "-r"))
                (pair (lit wire) (Opts on? o "-W"))
                (pair (lit window) (if (Opts on? o "-P") #t (Opts on? o "-B")))
                (pair (lit web) (Opts on? o "-B"))
                (pair (lit host) (Opts value o "-l" "127.0.0.1"))
                (pair (lit hold) (/ (* hold hz) 1000)))))))

; Runs SETTINGS with RUN, or says what is wrong with them: the exit status.
(def %with
  (fn (_ s run)
    (if (not (null? (Assoc entry (lit error) s)))
      (do (%say 2 (Str8 append "x-z80mc: " (Assoc get (lit error) s) "\n")) 2)
      (run s))))

(def z80mc-main
  (fn (_ args)
    (def o (Opts parse z80mc-options args))
    (def device (not (null? (Opts value o "-D"))))
    (def firmware (not (null? (Opts operands o))))
    (match
      ((not (null? (Opts unknown o)))
        (do (%say 2 (Str8 append "x-z80mc: no such option: " (Opts unknown o) "\n" (Opts usage z80mc-options))) 2))
      ((Opts on? o "-h") (do (%say 1 (Opts usage z80mc-options)) 0))
      ((Opts on? o "-V") (do (%say 1 (Str8 append "x-z80mc " z80mc-version "\n")) 0))
      ((not (null? (Opts value o "-m")))
        ((fn (_ failed)
           (if (null? failed) 0 (do (%say 2 (Str8 append "x-z80mc: " failed "\n")) 1)))
         (guard (e (Err text e)) (do (card-write (Opts value o "-m") (Opts operands o)) ()))))
      ((if device firmware #f)
        (do (%say 2 (Str8 append "x-z80mc: -D runs a real card and a firmware file an emulated one: give one\n" (Opts usage z80mc-options))) 2))
      (firmware (%with (z80mc-emulator-settings o) emulate-run))
      (device (%with (z80mc-settings o) bridge-run))
      (#t (do (%say 2 (Str8 append "x-z80mc: give -D DEVICE for a real card, or a firmware file for an emulated one\n" (Opts usage z80mc-options))) 2)))))

(provide z80mc/cli z80mc-main z80mc-options z80mc-settings z80mc-emulator-settings z80mc-version)
