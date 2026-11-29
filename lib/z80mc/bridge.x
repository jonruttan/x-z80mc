; # x-z80mc -- the Z80 Membership Card on the network, on x-lang
;
; ## z80mc/bridge.x -- the bridge
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; One process holds the serial port.  What the card sends goes to every
; watcher's page over a WebSocket and to the one console connection; only
; the console's bytes go to the card.  A watcher's messages are read and
; dropped: the page having no input is not the guard, this is.
;
;   watch    http://HOST:WEB-PORT/   the page, its socket at /socket
;   console  telnet HOST CON-PORT    one connection at a time, both ways
;
; A watcher's socket carries two kinds of message: binary, the card's bytes,
; and text, the bridge's state as JSON (bridge-status).  The state goes out
; when it changes and with each ping.
;
; Bytes for the card wait in a queue and go one a write, a byte's time on
; the line apart (ten bits at the baud rate): the card loses a byte that
; follows another in the same write.  A watcher whose socket cannot take a
; frame is dropped, so the card's output never waits on one.  The proxies in
; front of a watcher close a silent socket, so each is pinged.
;
; The state is in cells at the top level, where a collect finds it; the loop
; collects as it turns, as nothing else would.

(module z80mc/bridge)

(import x/sys/web)
(import x/sys/socket)
(import x/sys/posix)
(import x/sys/file)
(import x/sys/gc)
(import x/repl/term)
(import x/core/doors char->int int% int/ ptr-set! str->ptr str-byte-ref str-make)
(import z80mc/telnet telnet-hello telnet-read telnet-escape)
(import z80mc/ring ring-make ring-put! ring-kept)
(import z80mc/page page-text)
(import z80mc/follow follow-unmark follow-tally follow-judge follow-next)

; Seconds between pings to the watchers.
(def %ping 30)

; The card's rates, the one the port is at first; where the last read ended
; in a mark; and the tally the next move is judged from (z80mc/follow).
(def %rates (pair () ()))
(def %mark (pair 0 ()))
(def %tally (pair follow-tally ()))

(def %fd (pair -1 ()))
(def %watchers (pair () ()))
(def %console (pair () ()))
(def %telnet (pair 0 ()))
(def %ring (pair () ()))
(def %queue (pair () ()))
(def %sent (pair (pair 0 0) ()))
(def %gap (pair 0 ()))
(def %pinged (pair 0 ()))
; When the card last sent anything, in seconds, 0 for never; and the state
; the watchers were last told, (WATCHERS CONSOLE? BAUD).
(def %heard (pair 0 ()))
(def %told (pair () ()))
(def %in (str-make 256))
(def %one (str-make 1))

(def %log
  (fn (_ text)
    (def line (Str8 append "x-z80mc: " text "\n"))
    (File write 2 line (Str8 length line))))

(def %keep-if
  (fn (_ keep? l)
    (let go ((l l) (acc ()))
      (if (null? l)
        (let back ((a acc) (out ())) (if (null? a) out (back (rest a) (pair (first a) out))))
        (go (rest l) (if (keep? (first l)) (pair (first l) acc) acc))))))

(def %has? (fn (_ x l) (let go ((l l)) (if (null? l) #f (if (= (first l) x) #t (go (rest l)))))))
(def %length (fn (_ l) (let go ((l l) (n 0)) (if (null? l) n (go (rest l) (+ n 1))))))
(def %byte (fn (_ s i) (& (char->int (str-byte-ref s i)) 255)))

(def %bytes-of
  (fn (_ s n) (let go ((i (- n 1)) (acc ())) (if (< i 0) acc (go (- i 1) (pair (%byte s i) acc))))))

(def %str-of
  (fn (_ bytes n)
    (def out (str-make (if (= n 0) 1 n)))
    (def p (str->ptr out))
    (let go ((l bytes) (i 0)) (unless (null? l) (do (ptr-set! p i (first l) 1) (go (rest l) (+ i 1)))))
    out))

(def %writable? (fn (_ fd) (not (null? (Sys poll (list (pair fd (list (lit out)))) 0)))))

; A frame's first bytes (RFC 6455): whole, unmasked, its length in one byte
; or, from 126, in two more.  The kept output is the longest payload, so a
; length past two bytes is not written.
(def bridge-frame-head
  (fn (_ op n)
    (if (< n 126)
      (list (+ 128 op) n)
      (list (+ 128 op) 126 (& (>> n 8) 255) (& n 255)))))

(def %frame!
  (fn (_ fd op buf n)
    (def head (bridge-frame-head op n))
    (guard (_ #f)
      (Socket send-run fd (%str-of head (%length head)) (%length head))
      (when (> n 0) (Socket send-run fd buf n))
      #t)))

(def %to-watchers!
  (fn (_ op buf n)
    (%set-first! %watchers
      (%keep-if (fn (_ fd)
                  (if (and (%writable? fd) (%frame! fd op buf n)) #t
                    (do (Socket close fd) (%log "a watcher fell behind or left") #f)))
                (first %watchers)))))

; The bridge's state for a watcher's page: the rate the port is at, how many
; are watching, whether the console is held, and the seconds since the card
; last sent anything, -1 when it has not.
(def bridge-status
  (fn (_ baud watchers console? quiet)
    (Str8 append "{\"baud\":" (Str8 str baud) ",\"watchers\":" (Str8 str watchers)
                 ",\"console\":" (if console? "true" "false") ",\"quiet\":" (Str8 str quiet) "}")))

(def %state
  (fn (_) (list (%length (first %watchers)) (if (null? (first %console)) 0 1) (first (first %rates)))))

(def %status!
  (fn (_)
    (def text (bridge-status (first (first %rates)) (%length (first %watchers)) (not (null? (first %console)))
                             (if (= (first %heard) 0) -1 (- (Sys now) (first %heard)))))
    (%to-watchers! 1 text (Str8 length text))
    (%set-first! %told (%state))))

(def %same?
  (fn (_ a b)
    (let go ((a a) (b b))
      (match ((null? a) (null? b)) ((null? b) #f) ((= (first a) (first b)) (go (rest a) (rest b))) (#t #f)))))

; Tells the watchers when the state is not what they were last told.
(def %status-turn! (fn (_) (unless (%same? (first %told) (%state)) (%status!))))

; --- The console.
(def %console-drop!
  (fn (_)
    (unless (null? (first %console))
      (do (Socket close (first %console))
          (%set-first! %console ())
          (%log "console closed")))))

(def %console-send!
  (fn (_ buf n)
    (guard (_ (%console-drop!)) (Socket send-run (first %console) buf n))))

(def %console-out!
  (fn (_ buf n)
    (unless (null? (first %console))
      (if (let any ((i 0)) (if (< i n) (if (= (%byte buf i) 255) #t (any (+ i 1))) #f))
        (let ((out (telnet-escape (%bytes-of buf n))))
          (%console-send! (%str-of out (%length out)) (%length out)))
        (%console-send! buf n)))))

(def %queue!
  (fn (_ bytes)
    (unless (null? bytes)
      (%set-first! %queue
        (let back ((a (let rev ((l (first %queue)) (acc ())) (if (null? l) acc (rev (rest l) (pair (first l) acc)))))
                   (out bytes))
          (if (null? a) out (back (rest a) (pair (first a) out))))))))

; Microseconds from one time-of-day to a later one; past two seconds, two
; seconds, which is longer than anything here waits.
(def %since
  (fn (_ now then)
    (def secs (- (first now) (first then)))
    (if (> secs 1) 2000000 (+ (* secs 1000000) (- (rest now) (rest then))))))

(def %queue-turn!
  (fn (_)
    (unless (null? (first %queue))
      (let ((now (Sys time-of-day)))
        (when (>= (%since now (first %sent)) (first %gap))
          (do (ptr-set! (str->ptr %one) 0 (first (first %queue)) 1)
              (when (= (File write (first %fd) %one 1) 1)
                (do (%set-first! %queue (rest (first %queue)))
                    (%set-first! %sent now)))))))))

(def %console-in!
  (fn (_)
    (def bytes (guard (_ ()) (Socket recv-bytes (first %console) 256)))
    (if (null? bytes)
      (%console-drop!)
      (let ((read (telnet-read (first %telnet) bytes)))
        (%set-first! %telnet (first read))
        (%queue! (rest read))))))

(def %console-accept!
  (fn (_ lfd)
    (def c (Socket accept lfd))
    (if (null? (first %console))
      (do (%set-first! %console c)
          (%set-first! %telnet 0)
          (%console-send! (%str-of telnet-hello (%length telnet-hello)) (%length telnet-hello))
          (%log "console connected"))
      (do (guard (_ ()) (Socket send c "x-z80mc: the console is in use\r\n"))
          (Socket close c)))))

; --- Watchers.
(def %watch-accept!
  (fn (_ lfd)
    (def c (Socket accept lfd))
    (def request
      (if (null? (Sys poll (list (pair c (list (lit in)))) 2000)) ""
        (let ((s (guard (_ ()) (Socket recv c 4096)))) (if (null? s) "" s))))
    (def lower (Str8 downcase request))
    (match
      ((not (null? (Str8 index-of "upgrade: websocket" lower)))
        (let ((key (Web %header "sec-websocket-key:" request lower)))
          (if (null? key)
            (Socket close c)
            (let ((kept (ring-kept (first %ring))))
              (if (and (guard (_ #f)
                         (Socket send c (Str8 append "HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\n"
                                                     "Connection: Upgrade\r\nSec-WebSocket-Accept: " (Web accept-key key)
                                                     "\r\n\r\n"))
                         #t)
                       (%frame! c 2 (first kept) (rest kept)))
                (do (%set-first! %watchers (pair c (first %watchers)))
                    (%log "a watcher joined"))
                (Socket close c))))))
      ((Str8 starts? "GET / " request)
        (do (guard (_ ()) (Web %respond c "200 OK" "text/html; charset=utf-8" page-text))
            (Socket close c)))
      (#t
        (do (guard (_ ()) (Web %respond c "404 Not Found" "text/plain" "not found\n"))
            (Socket close c))))))

; Whatever a watcher sends is read and dropped; a close frame or a closed
; socket takes it off the list.
(def %watch-in!
  (fn (_ fd)
    (def bytes (guard (_ ()) (Socket recv-bytes fd 512)))
    (when (or (null? bytes) (= (& (first bytes) 15) 8))
      (do (Socket close fd)
          (%set-first! %watchers (%keep-if (fn (_ w) (not (= w fd))) (first %watchers)))
          (%log "a watcher left")))))

; --- The card.
; When the port last moved to another rate, and how long after it what is
; read is still from before, in microseconds.  An FT232R hands over what it
; holds when its latency timer runs out, 16 ms unless changed (the Linux
; driver's latency_timer); this is several of those.
(def %moved (pair (pair 0 0) ()))
(def %settle 100000)

(def %speed!
  (fn (_ fd baud)
    (Term modes! fd (list (pair (lit ispeed) baud) (pair (lit ospeed) baud)))))

; The port to the card's next rate, and the gap between bytes with it.
(def %speed-next!
  (fn (_)
    (%set-first! %rates (follow-next (first %rates)))
    (let ((baud (first (first %rates))))
      (def said (Str8 append "the card is at " (Str8 str baud) " baud"))
      (%speed! (first %fd) baud)
      (%set-first! %gap (int/ 10000000 baud))
      (%set-first! %queue ())
      (%set-first! %moved (Sys time-of-day))
      (%set-first! %mark 0)
      (%log said)
      (unless (null? (first %console))
        (let ((line (Str8 append "\r\nx-z80mc: " said "\r\n")))
          (%console-send! line (Str8 length line)))))))

(def %serial-in!
  (fn (_)
    (def n (File read (first %fd) %in 256))
    (if (= n 0)
      (do (%log "the serial port closed") (Sys exit 1))
      ; Just after a move the adapter is still handing over bytes it took in
      ; at the old rate: they are neither shown nor judged.
      (when (and (> n 0) (>= (%since (Sys time-of-day) (first %moved)) %settle))
        (let ((read (follow-unmark (first %mark) (%bytes-of %in n))))
          (def data (first (rest read)))
          (def judged (follow-judge (first %tally) data (first (rest (rest read)))))
          (%set-first! %mark (first read))
          (%set-first! %tally (first judged))
          (if (and (rest judged) (not (null? (rest (first %rates)))))
            ; What was just read came at the wrong rate: it is not shown.
            (%speed-next!)
            (unless (null? data)
              (let ((len (%length data)))
                (def buf (%str-of data len))
                (%set-first! %heard (Sys now))
                (ring-put! (first %ring) buf len)
                (%to-watchers! 2 buf len)
                (%console-out! buf len)))))))))

; The port raw, 8 data bits, no parity, one stop bit, no flow control, at
; the baud asked.  Answers the descriptor, or text saying what went wrong.
(def %open-serial
  (fn (_ device baud)
    (def fd (File open device (list (lit rdwr) (lit noctty) (lit nonblock))))
    (match
      ((< fd 0) (Str8 append "cannot open " device))
      ((null? (Term raw! fd)) (Str8 append device " is not a terminal"))
      ((not (Term modes! fd (list (pair (lit ispeed) baud) (pair (lit ospeed) baud)
                                  (pair (lit cs8) #t) (pair (lit parenb) #f) (pair (lit cstopb) #f)
                                  (pair (lit crtscts) #f) (pair (lit clocal) #t) (pair (lit cread) #t)
                                  (pair (lit vmin) 1) (pair (lit vtime) 0)
                                  ; What the port cannot read is marked, not dropped: z80mc/follow.
                                  (pair (lit parmrk) #t) (pair (lit inpck) #f) (pair (lit ignpar) #f)
                                  (pair (lit ignbrk) #f) (pair (lit brkint) #f) (pair (lit istrip) #f))))
        (Str8 append device " refused its settings"))
      (#t fd))))

(def %fds
  (fn (_ web-l con-l)
    (let add ((l (first %watchers))
              (acc (let ((base (list (pair (first %fd) (list (lit in)))
                                     (pair web-l (list (lit in)))
                                     (pair con-l (list (lit in))))))
                     (if (null? (first %console)) base
                       (pair (pair (first %console) (list (lit in))) base)))))
      (if (null? l) acc (add (rest l) (pair (pair (first l) (list (lit in))) acc))))))

; Runs until the port closes.  SETTINGS is an alist: device, baud, host,
; web-port, console-port, keep.  Answers an exit status when it cannot start.
(def bridge-run
  (fn (_ settings)
    (def get (fn (_ name) (Assoc get name settings)))
    (def bauds (get (lit bauds)))
    (def fd (%open-serial (get (lit device)) (first bauds)))
    (if (not (number? fd))
      (do (%log fd) 1)
      (let ((web-l (Socket tcp-listen-on (get (lit host)) (get (lit web-port))))
            (con-l (Socket tcp-listen-on (get (lit host)) (get (lit console-port)))))
        (%set-first! %fd fd)
        (%set-first! %ring (ring-make (get (lit keep))))
        (%set-first! %rates bauds)
        (%set-first! %gap (int/ 10000000 (first bauds)))
        (%set-first! %pinged (Sys now))
        (%log (Str8 append "card on " (get (lit device)) " at " (Str8 str (first bauds))
                           "; watch http://" (get (lit host)) ":" (Str8 str (Socket local-port web-l))
                           "/ ; console telnet " (get (lit host)) " " (Str8 str (Socket local-port con-l))))
        (let turn ((count 0))
          (when (= (int% count 256) 0) (Heap collect))
          (%queue-turn!)
          (let each ((ready (Sys poll (%fds web-l con-l) (if (null? (first %queue)) 1000 1))))
            (unless (null? ready)
              (let ((r (first (first ready))))
                (match
                  ((= r (first %fd)) (%serial-in!))
                  ((= r web-l) (%watch-accept! r))
                  ((= r con-l) (%console-accept! r))
                  ((and (not (null? (first %console))) (= r (first %console))) (%console-in!))
                  ((%has? r (first %watchers)) (%watch-in! r))
                  (#t ()))
                (each (rest ready)))))
          (when (>= (- (Sys now) (first %pinged)) %ping)
            (do (%set-first! %pinged (Sys now))
                (%to-watchers! 9 %in 0)
                (%status!)))
          (%status-turn!)
          (turn (+ count 1)))))))

(provide z80mc/bridge bridge-run bridge-frame-head bridge-status)
