; # x-z80mc -- the Z80 Membership Card on x-lang
;
; ## z80mc/emulate.x -- an emulated card, run
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; The card run in this process on its firmware (z80mc/machine), in place
; of a real one on a serial port: its console is this terminal, or
; standard input and output, and with a window its front panel and a
; terminal on its serial line (z80mc/window).  The settings come from
; z80mc/cli.

(module z80mc/emulate)

(import x/sys/posix)
(import x/sys/file)
(import x/sys/gc)
(import x/core/doors char->int str-byte-len str-byte-ref)
(import z80mc/machine machine-make machine-rom machine-card machine-card-save machine-card-dirty? machine-jit! machine-run! machine-sending machine-tick)
(import z80mc/console console-open console-close console-terminal? console-drain! console-feed!)
(import z80mc/window window-front window-open window-close window-feed! window-turn!)

(def %say (fn (_ fd text) (Sys fd-write fd text)))

; The bytes of the string S.
(def %bytes-of
  (fn (_ s)
    (let go ((i (- (str-byte-len s) 1)) (acc ()))
      (if (< i 0) acc (go (- i 1) (pair (& (char->int (str-byte-ref s i)) 255) acc))))))

; Whether the bytes P come one after another somewhere in the bytes L.
(def %starts? (fn (self p l) (if (null? p) #t (if (null? l) #f (if (= (first p) (first l)) (self (rest p) (rest l)) #f)))))
(def %holds? (fn (self p l) (if (%starts? p l) #t (if (null? l) #f (self p (rest l))))))

(def %micros(fn (_) ((fn (_ t) (+ (* (first t) 1000000) (rest t))) (Sys time-of-day))))

; The run: slices of a hundredth of a second of the machine's time.
; Between them input is read, output written and the window, if there is
; one, given its turn; and unless turbo the host's clock is waited for.
; It ends at the stop time, on Ctrl-P q, when the window is closed, or,
; with no window and no stop time, once input has ended, everything sent
; in has been received and the machine has sent nothing for a second.
(def %run
  (fn (_ m s con win)
    (def hz (Assoc get (lit hz) s))
    (def hold (Assoc get (lit hold) s))
    (def slice (/ hz 100))
    (def stop (if (= (Assoc get (lit run-ms) s) 0) () (/ (* (Assoc get (lit run-ms) s) hz) 1000)))
    (def turbo (Assoc get (lit turbo) s))
    (def began (%micros))
    (def forever (if (null? win) (console-terminal? con) #t))
    (def after (Assoc get (lit after) s))
    ; The tail of what has been sent, as bytes, while input waits for the
    ; text's bytes.
    (def want (if (null? after) () (%bytes-of after)))
    (def seen (pair () (null? after)))
    (def sent!
      (fn (_ out)
        (unless (if (rest seen) #t (null? out))
          (do (def got (List append (first seen) out))
              (if (%holds? want got)
                (set! seen (pair () #t))
                ((fn (_ n keep) (set! seen (pair (if (< keep n) (List drop (- n keep) got) got) #f)))
                 (List length got) (List length want)))))))
    ((fn (self open idle n)
       (def t (machine-tick m))
       (def fed (if open (if (rest seen) (console-feed! m con hold) #t) (lit eof)))
       (match
         ((eq? fed (lit quit)) 0)
         ((if (null? win) #f (not (window-turn! win m hold))) 0)
         ((if (null? stop) #f (>= t stop)) 0)
         ((if forever #f (if (null? stop) (> idle 100) #f)) 0)
         (#t
           (do (machine-run! m ((fn (_ to) (if (null? stop) to (if (< stop to) stop to))) (+ t slice)))
               (def out (console-drain! m))
               (unless (null? win) (window-feed! win out))
               (sent! out)
               ; x collects only when asked.
               (when (= (& n 63) 0) (Heap collect))
               (unless turbo
                 ((fn (_ ahead) (when (> ahead 0) (Sys usleep ahead)))
                  (- (/ (* (machine-tick m) 1000000) hz) (- (%micros) began))))
               (self (not (eq? fed (lit eof)))
                     (if (if (eq? fed (lit eof)) (if (null? out) (= (machine-sending m) 0) #f) #f) (+ idle 1) 0)
                     (+ n 1))))))
     #t 0 1)))

; The machine made and run as the settings S say: the exit status.
(def %start
  (fn (_ s rom)
    (def card (if (null? (Assoc get (lit sd) s)) () (machine-card (Assoc get (lit sd) s))))
    (def m (machine-make rom (Assoc get (lit hz) s) (Assoc get (lit baud) s)
             (if (null? card) (Assoc get (lit sio) s) card)))
    (unless (machine-jit!)
      (%say 2 "x-z80mc: no compiled processor on this host; running the pure one, far slower than the machine\n"))
    (def win (if (Assoc get (lit window) s)
               (window-open (window-front (Assoc get (lit web) s)) (Assoc get (lit host) s))
               ()))
    (def con (console-open (Assoc get (lit wire) s)))
    (def failed (guard (e e) (do (%run m s con win) ())))
    (console-close con)
    (unless (null? win) (window-close win))
    ; What was written to the card goes back to its file.
    (when (if (Assoc get (lit read-only) s) #f (machine-card-dirty? m))
      (guard (e (%say 2 (Str8 append "x-z80mc: " (Err text e) "\n")))
        (machine-card-save m (Assoc get (lit sd) s))))
    (if (null? failed) 0
      (do (%say 2 (Str8 append "x-z80mc: " (guard (e "the run failed") (Err text failed)) "\n")) 1))))

; The run the settings S ask for: the firmware and the card read, and the
; machine run.  The exit status.
(def emulate-run
  (fn (_ s)
    (def missing
      (match ((null? (File type (Assoc get (lit rom) s))) (Assoc get (lit rom) s))
             ((null? (Assoc get (lit sd) s)) ())
             ((null? (File type (Assoc get (lit sd) s))) (Assoc get (lit sd) s))
             (#t ())))
    (def rom
      (if (null? missing)
        (guard (e (pair () (Err text e))) (pair (machine-rom (Assoc get (lit rom) s)) ()))
        (pair () (Str8 append "no such file: " missing))))
    (if (str? (first rom)) (%start s (first rom))
      (do (%say 2 (Str8 append "x-z80mc: " (rest rom) "\n")) 1))))

(provide z80mc/emulate emulate-run)
