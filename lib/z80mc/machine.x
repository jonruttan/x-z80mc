; # x-z80mc -- the Z80 Membership Card on x-lang
;
; ## z80mc/machine.x -- the machine: a Z80, its memory, front panel and serial line
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; The Z80 Membership Card (Lee Hart, Sunrise EV; firmware by Josh Bensadon)
; is a Z80 at 4 MHz with 32K of ROM and 32K of RAM, and a front panel
; after the Heathkit H8's: seven 7-segment digits, seven lamps under them
; and sixteen keys, with a serial line on the same port, driven a bit at a
; time.  Its SIO board adds 512K of RAM in sixteen banks under the ROM, an
; 8250 UART, and a micro-SD card driven a bit at a time through a latch.
; This module is those boards with no host around them: the CPU board and
; front panel always, and the SIO board when the machine is made with one.
;
; Memory.  8000-FFFF is the CPU board's RAM.  0000-7FFF reads the ROM.
; With the SIO board it reads the ROM while latch bit 1 is 0 and the bank
; of RAM selected while it is 1, and a write there always goes to the
; bank; with no SIO board a write there is lost.
;
; The front panel's port answers at 40 to 5F:
;
;     OUT   bits 0-6 the segments of the next column, bit 7 serial out.
;           Every write moves the column on by one, of eight, and lets the
;           timer's interrupt go.
;     IN    bits 0-2 the column; bit 3 low while that column's key of 0-7
;           is down; bit 4 low while its key of 8-E is; bit 5 high while F
;           is; bit 6 the timer's interrupt; bit 7 serial in.
;
; A segment byte's bits are D E F B A G C from bit 0, lit when set.
; Columns 0 to 6 are the digits, left to right, and column 7 the lamps,
; bit 6 the leftmost.  A reading of the display is the eight bytes last
; written, one a column.
;
; The interrupt line is held while the timer's interrupt is set or serial
; in is low.  The timer sets its interrupt every 4096 states, 1.024 ms,
; and any write to the port clears it.
;
; The bit-banged serial line.  Out: a start bit begins a frame, sampled a
; bit and a half later and then every bit, eight data bits and a stop; a
; frame whose stop bit is high is a byte.  In: a byte waiting is sent when
; the processor next has interrupts enabled, since the firmware receives
; by the interrupt its start bit makes, and no sooner than a frame after
; the last.  Bits are timed in states: 416 2/3 a bit at 4 MHz and 9600
; baud.
;
; The SIO board's ports:
;
;     OUT C0-C7   the latch: bit 0 of the byte to the bit the port names.
;                 0 the card's clock, low and ready to pulse when 1;
;                 1 RAM for ROM at 0000-7FFF; 4 the card's select, low to
;                 select; 5 the card's data in; 6 a lamp; 7 the UART's
;                 reset.  A reset clears all eight.
;     IN  C0      pulses the card's clock once.
;     C8-CF       the 8250: C8 data, or the divisor's low byte while line
;                 control's bit 7 is set; C9 interrupt enable, or the
;                 divisor's high byte; CB line control; CC modem control,
;                 whose low four bits select the bank; CD line status,
;                 bit 0 a byte waiting, bit 1 an overrun since it was
;                 last read, and bits 5 and 6 the transmitter free; CE
;                 modem status, whose bit 7 is the card's data out,
;                 turned over; CF a scratch byte.
;
; The modem control outputs are turned over on the board, so the bank
; selected is 15 less the four bits written, and a reset selects bank 15.
;
; The UART sends a byte at once.  It receives into one holding register,
; as the 8250 does, by either of two ways in.  send-wire! puts bytes on
; the wire at the line's rate, as a sender such as an XMODEM program
; does: a byte that comes before the one before it is read takes its
; place, and line status shows the overrun.  What send! sends in instead
; arrives as a patient typist would send it, since CP/M keeps one
; character typed while it is busy and loses the rest, and loses that one
; at a warm boot: a byte no sooner than a character's time after the last
; was read, nor until the machine has been quiet for a fiftieth of a
; second; and after a carriage return, not for two seconds, nor until it
; has been quiet for one, a block of the card taking a tenth of a second
; to read.  A command that works in
; silence for longer than that can still lose what follows it: a run that
; must not waits for the prompt before it sends (the command line's
; --after does, once).  With the SIO
; board the firmware's console is the UART, and send! and take! are its
; bytes; the bit-banged line still runs, and take-serial! has what it
; sent.
;
; The card is an SDHC card in SPI mode: CMD0, CMD8, CMD55 and ACMD41,
; CMD58, CMD17 to read a block of 512 bytes, CMD24 to write one, CMD13 for
; its status.  A byte goes each way in eight pulses of the clock, the
; card's bit read before each pulse and the machine's taken on it.  The
; card's image is a buffer the machine is given: a block is read from it
; and written to it where it lies, and card-dirty? says whether any has
; been written.
;
; Keys F and 0 held together reset the machine, as the card's own gate
; does.
(module z80mc/machine)

(import cpu/z80)
(import x/type/vector)
(import x/codec/bytes)
(import x/sys/file)
(import x/sys/gc)

(import x/core/doors char->int int& int* int+ int- int/ int< int<< int= int>> int->ptr mem-copy obj-ref obj-set! ptr->int ptr-ref ptr-ref-word ptr-set! ptr-set-word! str->ptr str-byte-len str-byte-ref str-make)

(def %fail (fn (_ what) (Err raise (lit zmc) what ())))

; --- The machine's words in the processor's scratch ------------------------------
;
; The first run are the ones the port in the processor uses; the rest are
; this module's own, kept as words because the run's loop reads a dozen of
; them between instructions.  A clock nothing is due at is %never.

(def %w (Z80 words))
(def %COL (int+ %w 0))        ; the column, 0 to 7
(def %SEG (int+ %w 1))        ; eight columns' segments
(def %KEYS (int+ %w 9))       ; eight columns' key bits, as port bits 3-5
(def %TFLAG (int+ %w 17))     ; 1 while the timer's interrupt is set
(def %RXL (int+ %w 18))       ; serial in's level
(def %TXL (int+ %w 19))       ; serial out's level
(def %TXACT (int+ %w 20))     ; 1 while a frame is being read

(def %TX-AT (int+ %w 21))     ; when the frame being read is next sampled
(def %TX-N (int+ %w 22))      ; how many of its bits are in
(def %TX-BYTE (int+ %w 23))
(def %TX-FROM (int+ %w 24))   ; when its start bit began
(def %RX-ON (int+ %w 25))     ; 1 while a byte is on the line
(def %RX-AT (int+ %w 26))     ; when its start bit began
(def %RX-BYTE (int+ %w 27))
(def %RX-NEXT (int+ %w 28))   ; when the line next changes
(def %RX-FREE (int+ %w 29))   ; the soonest the next byte may start
(def %TIMER-AT (int+ %w 30))  ; the timer's next interrupt
(def %KEY-NEXT (int+ %w 31))  ; the soonest a key is let go
(def %KEY-AT (int+ %w 32))    ; sixteen keys: when each is let go
(def %WATCH-AT (int+ %w 48))  ; when to start watching for interrupts enabled
(def %HZ (int+ %w 49))
(def %BAUD (int+ %w 50))
(def %SIO (int+ %w 51))       ; 1 with an SIO board
(def %LATCH (int+ %w 52))     ; the latch's eight bits
(def %SR-IN (int+ %w 60))     ; the card's byte coming in, a bit a pulse
(def %SR-OUT (int+ %w 61))    ; the card's byte going out, its next bit at bit 7
(def %SR-N (int+ %w 62))      ; pulses since the last whole byte
(def %READY (int+ %w 63))     ; 1 while the UART has a byte waiting
(def %ROM-AT (int+ %w 64))    ; what 0000-7FFF is read through for the ROM
(def %BANK-AT (int+ %w 65))   ; and for the bank selected
(def %BANK (int+ %w 66))
(def %LCR (int+ %w 67))       ; the UART's registers
(def %MCR (int+ %w 68))
(def %IER (int+ %w 69))
(def %DLL (int+ %w 70))
(def %DLM (int+ %w 71))
(def %SCR (int+ %w 72))
(def %UART-AT (int+ %w 73))   ; when the UART's next byte arrives
(def %UART-HOLD (int+ %w 74)) ; the soonest one may
(def %UART-LINE (int+ %w 75)) ; 1 from a carriage return read until the next byte arrives
(def %RBR (int+ %w 76))       ; the byte received, held until the next comes
(def %OVERRUN (int+ %w 77))   ; 1 once a byte has come over one not read
(def %WIRE-AT (int+ %w 78))   ; when the next byte on the wire is in
(def %words (int+ %w 79))

(def %never 4611686018427387904)
(def %timer-period 4096)

(def %TICK (Z80 word (lit tick)))
(def %LIMIT (Z80 word (lit limit)))
(def %STATUS (Z80 word (lit status)))
(def %IRQ (Z80 word (lit irq)))
(def %PORT (Z80 word (lit port)))
(def %VALUE (Z80 word (lit value)))
(def %RD (Z80 word (lit read-pages)))
(def %WR (Z80 word (lit write-pages)))

; --- The port in the processor ---------------------------------------------------

(def %m (fn (_ k) `(%mem-ref a ,k)))
(def %s (fn (_ k v) `(%mem-set! a ,k ,v)))
(def %port (%m (Z80 word (lit port))))
(def %value (Z80 word (lit value)))
(def %tmp (Z80 word (lit temp)))
(def %ours `(= (& ,%port 224) 64))

(def %sio `(= (& ,%port 240) 192))
(def %stop (fn (_ n) (%s (Z80 word (lit status)) n)))

; IN.  The front panel's port.  On the SIO board, the three ports the
; firmware reads a bit at a time or in a loop: C0 pulses the card's clock,
; taking the data-in bit and moving the byte going out on a bit, and the
; eighth pulse stops the run with status 6 for the byte to be dealt with;
; CE is the card's bit, turned over; CD is the UART's status.  Any other
; port stops the run as an IN.
(def %in
  `(if ,%ours
     ,(%s %value `(+ (+ (+ ,(%m %COL) (%mem-ref-at a (+ ,%KEYS ,(%m %COL)))) (<< ,(%m %TFLAG) 6)) (<< ,(%m %RXL) 7)))
     (if (= (+ ,(%m %SIO) (if ,%sio 1 0)) 2)
       (if (= ,%port 192)
         (do ,(%s %value 255)
             (if (= ,(%m %LATCH) 1)
               (do ,(%s %SR-IN `(+ (& (<< ,(%m %SR-IN) 1) 255) ,(%m (int+ %LATCH 5))))
                   ,(%s %SR-OUT `(+ (& (<< ,(%m %SR-OUT) 1) 255) 1))
                   ,(%s %SR-N `(+ ,(%m %SR-N) 1))
                   (if (= ,(%m %SR-N) 8) (do ,(%s %SR-N 0) ,(%stop 6)) 0))
               0))
         (if (= ,%port 206)
           ,(%s %value `(- 128 (& ,(%m %SR-OUT) 128)))
           (if (= ,%port 205)
             (do ,(%s %value `(+ (+ 96 ,(%m %READY)) (<< ,(%m %OVERRUN) 1)))
                 ,(%s %OVERRUN 0))
             ,(%stop 1))))
       ,(%stop 1))))

; OUT.  The front panel's port: a write moves the column on, shows its
; segments there and lets the timer's interrupt go, which leaves the line
; held only by serial in; then the serial level, and a fall while no frame
; is being read stops the run with status 5.  On the SIO board, the latch:
; the bit is kept, and bit 1 changes what 0000-7FFF is read through.  Any
; other port stops the run as an OUT.
(def %out
  `(if ,%ours
     (do ,(%s %COL `(& (+ ,(%m %COL) 1) 7))
         (%mem-set-at! a (+ ,%SEG ,(%m %COL)) (& ,(%m %value) 127))
         ,(%s %TFLAG 0)
         ,(%s (Z80 word (lit irq)) `(- 1 ,(%m %RXL)))
         ,(%s %tmp `(>> ,(%m %value) 7))
         (if (= ,(%m %tmp) ,(%m %TXL)) 0
           (do ,(%s %TXL (%m %tmp))
               (if (= (+ ,(%m %tmp) ,(%m %TXACT)) 0) ,(%stop 5) 0))))
     (if (= (+ ,(%m %SIO) (if (= (& ,%port 248) 192) 1 0)) 2)
       (do (%mem-set-at! a (+ ,%LATCH (& ,%port 7)) (& ,(%m %value) 1))
           (if (= ,%port 193)
             (do ,(%s %tmp `(if (= (& ,(%m %value) 1) 0) ,(%m %ROM-AT) ,(%m %BANK-AT)))
                 ,(%s (Z80 word (lit read-pages)) (%m %tmp))
                 ,(%s (int+ (Z80 word (lit read-pages)) 1) (%m %tmp)))
             0))
       ,(%stop 2))))

(def %engine (Z80 engine (lit zmc) %words %in %out))

; --- A machine: a vector, read with obj-ref, element I at I + 1 ------------------

(def %CPU 1)
(def %ROM 2)          ; 32K
(def %RAM 3)          ; 32K
(def %PTR 4)          ; a pointer to the scratch
(def %AT 5)           ; the scratch's address
(def %TX-OUT 6)       ; bytes sent and not yet taken, newest first
(def %RX-Q 7)         ; bytes waiting to be sent in
(def %BANKS 8)        ; with an SIO board, its 512K: sixteen banks of 32K
(def %UART-OUT 9)     ; bytes the UART sent and not yet taken, newest first
(def %UART-Q 10)      ; bytes waiting for the UART to receive
(def %CARD 11)        ; the card's image, or nil for an empty slot
(def %CARD-SIZE 12)   ; its length in bytes
(def %C-MODE 13)      ; what the card is in the middle of
(def %C-N 14)         ; how far through
(def %C-AT 15)        ; where in the image
(def %C-CMD 16)       ; a command's bytes so far, newest first
(def %C-Q 17)         ; bytes it has yet to answer with
(def %C-DIRTY 18)     ; #t once a block has been written
(def %HEAP-MARK 19)   ; the heap's object count at which to collect
(def %UART-W 20)      ; bytes on the wire to the UART, at the line's rate
(def %RX-QB 21)       ; more bytes to send in after %RX-Q's, newest first
(def %UART-QB 22)     ; more bytes for the UART after %UART-Q's, newest first
(def %UART-WB 23)     ; more bytes for the wire after %UART-W's, newest first
(def %fields 23)

; A queue is two fields: the front, oldest first, and the back, newest
; first, which becomes the front when the front runs out.  A byte queued
; or taken costs the same however long the queue is.
(def %q-push!
  (fn (_ m back bytes)
    (obj-set! m back (List append (List reverse bytes) (obj-ref m back)))))

; The front, the back moved into it first if it is empty.
(def %q-front
  (fn (_ m front back)
    (when (if (null? (obj-ref m front)) (not (null? (obj-ref m back))) #f)
      (do (obj-set! m front (List reverse (obj-ref m back)))
          (obj-set! m back ())))
    (obj-ref m front)))

(def %q-length
  (fn (_ m front back)
    (int+ (List length (obj-ref m front)) (List length (obj-ref m back)))))

(def %cpu (fn (_ m) (obj-ref m %CPU)))
(def %rd (fn (_ m i) (ptr-ref-word (obj-ref m %PTR) (int* i %word-size))))
(def %wr (fn (_ m i v) (ptr-set-word! (obj-ref m %PTR) (int* i %word-size) v)))
(def %tick (fn (_ m) (%rd m %TICK)))

(def %byte (fn (_ buf at) (int& (ptr-ref (str->ptr buf) at 1) 255)))

(def %sio? (fn (_ m) (int= (%rd m %SIO) 1)))

; The byte the processor reads at ADDR as memory is mapped now; or, given a
; bank, 0 to 15, the byte of that bank of the SIO board's RAM, whatever is
; mapped.
(def machine-read
  (fn (_ m addr . bank)
    (def a (int& addr 65535))
    (match
      ((not (null? bank))
        (if (%sio? m) (%byte (obj-ref m %BANKS) (int+ (int* (int& (first bank) 15) 32768) (int& a 32767)))
          (%fail "there is no SIO board, and so no banks")))
      ((not (int< a 32768)) (%byte (obj-ref m %RAM) (int- a 32768)))
      ((if (%sio? m) (int= (%rd m (int+ %LATCH 1)) 1) #f)
        (%byte (obj-ref m %BANKS) (int+ (int* (%rd m %BANK) 32768) a)))
      (#t (%byte (obj-ref m %ROM) a)))))

; The bank selected by the modem control register as it stands, and
; 0000-7FFF read and written through it.
(def %bank!
  (fn (_ m)
    (def bank (int- 15 (int& (%rd m %MCR) 15)))
    (def at (int+ (ptr->int (str->ptr (obj-ref m %BANKS))) (int* bank 32768)))
    (%wr m %BANK bank)
    (%wr m %BANK-AT at)
    (%wr m %WR at)
    (%wr m (int+ %WR 1) at)
    (when (int= (%rd m (int+ %LATCH 1)) 1)
      (do (%wr m %RD at) (%wr m (int+ %RD 1) at)))))

; The interrupt line as the timer and serial in leave it.
(def %line! (fn (_ m) (%wr m %IRQ (if (int= (%rd m %TFLAG) 1) 1 (int- 1 (%rd m %RXL))))))

; --- Reset ---------------------------------------------------------------------------------
;
; The processor, the port, the keys, the serial line and the clock as power
; on leaves them.  RAM keeps what it holds, which is how the firmware
; tells a reset from a power on.

(def machine-reset!
  (fn (_ m)
    (def hz (%rd m %HZ))
    (def baud (%rd m %BAUD))
    (def sio (%rd m %SIO))
    (Z80 reset! (%cpu m))
    ((fn (self i) (when (int< i %words) (do (%wr m i 0) (self (int+ i 1))))) %w)
    (%wr m %HZ hz) (%wr m %BAUD baud) (%wr m %SIO sio)
    ((fn (self c) (when (int< c 8) (do (%wr m (int+ %KEYS c) 24) (self (int+ c 1))))) 0)
    ((fn (self k) (when (int< k 16) (do (%wr m (int+ %KEY-AT k) %never) (self (int+ k 1))))) 0)
    (%wr m %RXL 1) (%wr m %TXL 1)
    (%wr m %TX-AT %never) (%wr m %RX-NEXT %never) (%wr m %KEY-NEXT %never) (%wr m %WATCH-AT %never)
    (%wr m %UART-AT %never) (%wr m %WIRE-AT %never)
    (%wr m %TIMER-AT %timer-period)
    (obj-set! m %TX-OUT ())
    (obj-set! m %RX-Q ()) (obj-set! m %RX-QB ())
    (obj-set! m %UART-OUT ())
    (obj-set! m %UART-Q ()) (obj-set! m %UART-QB ())
    (obj-set! m %UART-W ()) (obj-set! m %UART-WB ())
    (obj-set! m %C-MODE 0) (obj-set! m %C-N 0) (obj-set! m %C-CMD ()) (obj-set! m %C-Q ())
    (obj-set! m %HEAP-MARK 0)
    ; The latch cleared: the ROM read, the card's clock high and still.
    ; Modem control cleared: bank 15.
    (when (int= sio 1)
      (do (%wr m %SR-OUT 255)
          (%wr m %ROM-AT (ptr->int (str->ptr (obj-ref m %ROM))))
          (%wr m %RD (%rd m %ROM-AT))
          (%wr m (int+ %RD 1) (%rd m %ROM-AT))
          (%bank! m)))
    m))

; A machine with ROM, a string of 32768 bytes, running at HZ states a
; second with its bit-banged serial line at BAUD.  With nothing more it is
; the CPU board and the front panel.  One more makes it have the SIO board
; too: #t with no card in the slot, or a card, (IMAGE . LENGTH), the
; image a string of LENGTH bytes, a whole number of 512-byte blocks, which
; the machine reads and writes in place.
(def machine-make
  (fn (_ rom hz baud . sio)
    (def m (Vector make %fields ()))
    (def cpu (Z80 make %engine))
    (def ram (first (Bytes zeros 32768)))
    (obj-set! m %CPU cpu)
    (obj-set! m %ROM rom)
    (obj-set! m %RAM ram)
    (obj-set! m %PTR (str->ptr (Z80 scratch cpu)))
    (obj-set! m %AT (Z80 address cpu))
    (Z80 map! cpu 0 2 rom 0 () 0)
    (Z80 map! cpu 2 2 ram 0 ram 0)
    (%wr m %HZ hz)
    (%wr m %BAUD baud)
    (unless (if (null? sio) #t (not (first sio)))
      (do (obj-set! m %BANKS (first (Bytes zeros 524288)))
          (%wr m %SIO 1)
          (when (pair? (first sio))
            (do (unless (int= (int& (rest (first sio)) 511) 0) (%fail "a card's image is a whole number of 512-byte blocks"))
                (obj-set! m %CARD (first (first sio)))
                (obj-set! m %CARD-SIZE (rest (first sio)))))))
    (machine-reset! m)))

; The card image in the file at PATH: (IMAGE . LENGTH), for machine-make.
(def machine-card
  (fn (_ path)
    (def size (Assoc get (lit size) (File stat path)))
    (when (if (int< size 512) #t (not (int= (int& size 511) 0)))
      (%fail (Str8 append "a card's image is a whole number of 512-byte blocks, and " path " is " (Str8 str size) " bytes")))
    (def fd (File open path (lit rdonly)))
    (def buf (str-make size))
    (def n (File read fd buf size))
    (File close fd)
    (unless (int= n size) (%fail (Str8 append "could not read " path)))
    (pair buf size)))

; The card's image written to the file at PATH.
(def machine-card-save
  (fn (_ m path)
    (when (null? (obj-ref m %CARD)) (%fail "there is no card"))
    (def fd (File open path (list (lit wronly) (lit creat) (lit trunc))))
    (def n (File write fd (obj-ref m %CARD) (obj-ref m %CARD-SIZE)))
    (File close fd)
    (unless (int= n (obj-ref m %CARD-SIZE)) (%fail (Str8 append "could not write " path)))
    (obj-set! m %C-DIRTY ())
    n))

(def machine-card-dirty? (fn (_ m) (not (null? (obj-ref m %C-DIRTY)))))
(def machine-sio? %sio?)
(def machine-bank (fn (_ m) (%rd m %BANK)))

(def machine-jit! (fn (_) (Z80 jit! %engine)))

; --- A ROM image -------------------------------------------------------------------------
;
; 32K, from a file of Intel HEX records, as the firmware is published, or
; from one of the bytes themselves.

(def %hex-digit
  (fn (_ c)
    (match ((if (int< 47 c) (int< c 58) #f) (int- c 48))
           ((if (int< 64 c) (int< c 71) #f) (int- c 55))
           ((if (int< 96 c) (int< c 103) #f) (int- c 87))
           (#t (%fail "a HEX record holds a character that is no hex digit")))))

(def %from-hex
  (fn (_ text)
    (def rom (first (Bytes zeros 32768)))
    (def n (str-byte-len text))
    (def at (fn (_ i) (char->int (str-byte-ref text i))))
    (def byte (fn (_ i) (int+ (int* 16 (%hex-digit (at i))) (%hex-digit (at (int+ i 1))))))
    ; I is at a record's colon: its length, address and type, then its bytes.
    ((fn (self i)
       (match
         ((not (int< i n)) rom)
         ((not (int= (at i) 58)) (self (int+ i 1)))
         (#t
           (do (def count (byte (int+ i 1)))
               (def addr (int+ (int* 256 (byte (int+ i 3))) (byte (int+ i 5))))
               (when (int= (byte (int+ i 7)) 0)
                 ((fn (put k)
                    (when (int< k count)
                      (do (when (int< (int+ addr k) 32768)
                            (ptr-set! (str->ptr rom) (int+ addr k) (byte (int+ i (int+ 9 (int* 2 k)))) 1))
                          (put (int+ k 1)))))
                  0))
               (self (int+ i (int+ 11 (int* 2 count))))))))
     0)))

(def machine-rom
  (fn (_ path)
    (def size (Assoc get (lit size) (File stat path)))
    (def fd (File open path (lit rdonly)))
    (def buf (str-make (if (int< size 32768) 32768 size)))
    (def n (File read fd buf size))
    (File close fd)
    (match
      ((not (int= n size)) (%fail (Str8 append "could not read " path)))
      ((int= (%byte buf 0) 58) (%from-hex (File read-all path)))
      ((int= size 32768) buf)
      (#t (%fail (Str8 append "a ROM image is Intel HEX or 32768 bytes, and " path " is neither"))))))

; --- Keys -------------------------------------------------------------------------------------
;
; 0 to 15 are the keys 0 to F.  Keys 0-7 are in the column of their number
; and pull bit 3 low; 8-E are in the column of their number less 8 and
; pull bit 4 low; F raises bit 5 in every column.

(def %down? (fn (_ m k) (int< (%rd m (int+ %KEY-AT k)) %never)))

(def %keys!
  (fn (_ m)
    (def f (if (%down? m 15) 32 0))
    ((fn (self c)
       (when (int< c 8)
         (do (%wr m (int+ %KEYS c)
               (int+ f (int+ (if (%down? m c) 0 8)
                             (if (if (int< c 7) (%down? m (int+ c 8)) #f) 0 16))))
             (self (int+ c 1)))))
     0)
    (%wr m %KEY-NEXT
      ((fn (self k best)
         (if (int< k 16)
           (self (int+ k 1) ((fn (_ at) (if (int< at best) at best)) (%rd m (int+ %KEY-AT k))))
           best))
       0 %never))))

; Key K held down for STATES from now.  F and 0 down together reset the
; machine, and stay down for their time.
(def machine-press!
  (fn (_ m k states)
    (when (if (int< k 0) #t (int< 15 k)) (%fail "a key is 0 to 15"))
    (%wr m (int+ %KEY-AT k) (int+ (%tick m) (if (int< states 1) 1 states)))
    (when (if (%down? m 15) (%down? m 0) #f)
      (do (def f (int- (%rd m (int+ %KEY-AT 15)) (%tick m)))
          (def zero (int- (%rd m %KEY-AT) (%tick m)))
          (machine-reset! m)
          (%wr m (int+ %KEY-AT 15) f)
          (%wr m %KEY-AT zero)))
    (%keys! m)))

(def machine-key-down? %down?)

(def %keys-up!
  (fn (_ m t)
    ((fn (self k)
       (when (int< k 16)
         (do (unless (int< t (%rd m (int+ %KEY-AT k))) (%wr m (int+ %KEY-AT k) %never))
             (self (int+ k 1)))))
     0)
    (%keys! m)))

; --- Serial in ------------------------------------------------------------------------------------

; The clock K bits after a frame that began at FROM.
(def %bit-at (fn (_ m from k) (int+ from (int/ (int* k (%rd m %HZ)) (%rd m %BAUD)))))

; Start watching for interrupts enabled if a byte is waiting and the line
; is free, or put that off until it will be.
(def %rx-arm!
  (fn (_ m)
    (when (if (int= (%rd m %RX-ON) 1) #f (not (null? (%q-front m %RX-Q %RX-QB))))
      (if (int< (%tick m) (%rd m %RX-FREE))
        (%wr m %WATCH-AT (%rd m %RX-FREE))
        (Z80 watch! (%cpu m))))))

; BYTES, a list, queued to be sent in on the bit-banged line.
(def machine-send-serial!
  (fn (_ m bytes)
    (%q-push! m %RX-QB bytes)
    (when (int= (%rd m %WATCH-AT) %never) (%rx-arm! m))))

; BYTES, a list, queued for the console: the UART with an SIO board, the
; bit-banged line without.
(def machine-send!
  (fn (_ m bytes)
    (if (%sio? m)
      (do (%q-push! m %UART-QB bytes)
          (%uart-arm! m))
      (machine-send-serial! m bytes))))

; BYTES, a list, on the wire to the UART as a sender at the line's rate
; puts them, one a frame's time after the other however soon each is read:
; a byte that comes while the one before is still unread takes its place,
; and line status shows the overrun until it is next read.  Without an SIO
; board they go to the bit-banged line, which keeps its own time.
(def machine-send-wire!
  (fn (_ m bytes)
    (if (%sio? m)
      (do (%q-push! m %UART-WB bytes)
          (when (int= (%rd m %WIRE-AT) %never) (%wr m %WIRE-AT (int+ (%tick m) (%frame m)))))
      (machine-send-serial! m bytes))))

; How many bytes sent in have yet to be received.
(def machine-sending
  (fn (_ m)
    (int+ (int+ (int+ (%q-length m %RX-Q %RX-QB) (%rd m %RX-ON))
                (int+ (%q-length m %UART-Q %UART-QB) (%rd m %READY)))
          (%q-length m %UART-W %UART-WB))))

; The processor is about to run an instruction with interrupts enabled: the
; byte's start bit begins now, and holds the interrupt line.
(def %rx-start!
  (fn (_ m)
    (def q (%q-front m %RX-Q %RX-QB))
    (unless (null? q)
      (do (def t (%tick m))
          (%wr m %RX-BYTE (first q))
          (obj-set! m %RX-Q (rest q))
          (%wr m %RX-ON 1)
          (%wr m %RX-AT t)
          (%wr m %RX-NEXT (%bit-at m t 1))
          (%wr m %RXL 0)
          (%line! m)))))

; The line's level at clock T: start bit, eight data bits low first, stop
; bit; past the stop bit the line is free, and the next byte may start a
; frame and two bits later.
(def %rx-level!
  (fn (_ m t)
    (def bit (int/ (int* (int- t (%rd m %RX-AT)) (%rd m %BAUD)) (%rd m %HZ)))
    (if (int< 9 bit)
      (do (%wr m %RX-ON 0)
          (%wr m %RX-NEXT %never)
          (%wr m %RXL 1)
          (%wr m %RX-FREE (%bit-at m t 12))
          (unless (null? (%q-front m %RX-Q %RX-QB)) (%wr m %WATCH-AT (%rd m %RX-FREE))))
      (do (%wr m %RX-NEXT (int+ (%bit-at m (%rd m %RX-AT) (int+ bit 1)) 1))
          (%wr m %RXL
            (match ((int= bit 0) 0)
                   ((int= bit 9) 1)
                   (#t (int& (int>> (%rd m %RX-BYTE) (int- bit 1)) 1))))))
    (%line! m)))

; --- Serial out ---------------------------------------------------------------------------------

; Sample N of the frame that began at FROM: a bit and a half on, then a
; bit apart.
(def %sample-at
  (fn (_ m from n)
    (int+ from (int/ (int* (int+ (int* 2 n) 3) (%rd m %HZ)) (int* 2 (%rd m %BAUD))))))

(def %tx-start!
  (fn (_ m)
    (%wr m %TX-FROM (%tick m))
    (%wr m %TX-N 0)
    (%wr m %TX-BYTE 0)
    (%wr m %TX-AT (%sample-at m (%tick m) 0))
    (%wr m %TXACT 1)))

(def %tx-sample!
  (fn (self m t)
    (unless (int< t (%rd m %TX-AT))
      (do (def level (%rd m %TXL))
          (def n (%rd m %TX-N))
          (if (int< n 8)
            (do (%wr m %TX-BYTE (int+ (%rd m %TX-BYTE) (int<< level n)))
                (%wr m %TX-N (int+ n 1))
                (%wr m %TX-AT (%sample-at m (%rd m %TX-FROM) (int+ n 1))))
            (do (when (int= level 1) (obj-set! m %TX-OUT (pair (%rd m %TX-BYTE) (obj-ref m %TX-OUT))))
                (%wr m %TXACT 0)
                (%wr m %TX-AT %never)))
          (self m t)))))

; The bytes the bit-banged line has sent since the last take, oldest first.
(def machine-take-serial!
  (fn (_ m)
    (def out (List reverse (obj-ref m %TX-OUT)))
    (obj-set! m %TX-OUT ())
    out))

; The bytes the console has sent since the last take, oldest first: the
; UART's with an SIO board, when what the bit-banged line sent is dropped,
; and the bit-banged line's without.
(def machine-take!
  (fn (_ m)
    (if (%sio? m)
      (do (obj-set! m %TX-OUT ())
          (def out (List reverse (obj-ref m %UART-OUT)))
          (obj-set! m %UART-OUT ())
          out)
      (machine-take-serial! m))))

; --- The UART -----------------------------------------------------------------------------------

(def %dlab? (fn (_ m) (not (int= (int& (%rd m %LCR) 128) 0))))

; A byte's time on the wire in states: ten bits at the rate the divisor
; sets from the 8250's 1.8432 MHz clock, 115200 over the divisor, or at the
; machine's baud before one is set.
(def %frame
  (fn (_ m)
    (def div (int+ (int* (%rd m %DLM) 256) (%rd m %DLL)))
    (def rate (if (int= div 0) (%rd m %BAUD) (int/ 115200 div)))
    (int/ (int* 10 (%rd m %HZ)) rate)))

; A byte into the holding register, over any not yet read.
(def %uart-take!
  (fn (_ m b)
    (when (int= (%rd m %READY) 1) (%wr m %OVERRUN 1))
    (%wr m %RBR b)
    (%wr m %READY 1)))

; The next byte on the wire is in; the one after it a frame later.
(def %wire-in!
  (fn (_ m)
    ((fn (_ w)
       (unless (null? w)
         (do (obj-set! m %UART-W (rest w))
             (%uart-take! m (first w))
             (%wr m %WIRE-AT (if (null? (%q-front m %UART-W %UART-WB)) %never (int+ (%rd m %WIRE-AT) (%frame m)))))))
     (%q-front m %UART-W %UART-WB))))

; If a byte is waiting to arrive and none has, it arrives when it may.
(def %uart-arm!
  (fn (_ m)
    (when (if (int= (%rd m %READY) 1) #f (not (null? (%q-front m %UART-Q %UART-QB))))
      (%wr m %UART-AT ((fn (_ t hold) (if (int< t hold) hold t)) (%tick m) (%rd m %UART-HOLD))))))

; Nothing arrives before STATES from now.
(def %uart-hold!
  (fn (_ m states)
    ((fn (_ at) (when (int< (%rd m %UART-HOLD) at) (%wr m %UART-HOLD at))) (int+ (%tick m) states))
    (%uart-arm! m)))

(def %uart-in
  (fn (_ m reg)
    (match
      ((int= reg 0)
        (if (%dlab? m) (%rd m %DLL)
          ((fn (_ b)
             (if (int= (%rd m %READY) 0) b
               (do (%wr m %READY 0)
                   (%wr m %UART-LINE (if (int= b 13) 1 0))
                   (%uart-hold! m (if (int= b 13) (int* (%rd m %HZ) 2) (int/ (%rd m %HZ) 960)))
                   b)))
           (%rd m %RBR))))
      ((int= reg 1) (if (%dlab? m) (%rd m %DLM) (%rd m %IER)))
      ((int= reg 2) 1)
      ((int= reg 3) (%rd m %LCR))
      ((int= reg 4) (%rd m %MCR))
      ((int= reg 7) (%rd m %SCR))
      (#t 255))))

(def %uart-out!
  (fn (_ m reg v)
    (match
      ((int= reg 0)
        (if (%dlab? m) (%wr m %DLL v)
          (do (obj-set! m %UART-OUT (pair v (obj-ref m %UART-OUT)))
              (%uart-hold! m (if (int= (%rd m %UART-LINE) 1) (%rd m %HZ) (int/ (%rd m %HZ) 50))))))
      ((int= reg 1) (if (%dlab? m) (%wr m %DLM v) (%wr m %IER v)))
      ((int= reg 3) (%wr m %LCR v))
      ((int= reg 4) (do (%wr m %MCR (int& v 31)) (%bank! m)))
      ((int= reg 7) (%wr m %SCR v))
      (#t ()))))

; --- The card -----------------------------------------------------------------------------------
;
; MODE is 0 between commands, 1 while a command's six bytes come in, 2
; while a block read goes out, 3 while a write waits for its start token,
; and 4 while its 512 bytes and their check come in.  The answer to each
; byte is the byte the card will send during the next.

(def %card-byte (fn (_ m at) (%byte (obj-ref m %CARD) at)))

; The command whose six bytes are BYTES, oldest first, done: what the card
; answers with.
(def %card-do!
  (fn (_ m bytes)
    (def cmd (int& (first bytes) 63))
    (def arg ((fn (fold l n acc) (if (int= n 0) acc (fold (rest l) (int- n 1) (int+ (int* acc 256) (first l))))) (rest bytes) 4 0))
    (def in? (fn (_) (not (int< (obj-ref m %CARD-SIZE) (int+ (int* arg 512) 512)))))
    (obj-set! m %C-MODE 0)
    (obj-set! m %C-Q
      (match
        ((int= cmd 0) (list 1))
        ((int= cmd 8) (list 1 0 0 1 170))
        ((int= cmd 55) (list 1))
        ((int= cmd 41) (list 0))
        ((int= cmd 58) (list 0 192 255 128 0))
        ((int= cmd 13) (list 0 0))
        ((int= cmd 16) (list 0))
        ((int= cmd 17)
          (if (in?)
            (do (obj-set! m %C-MODE 2) (obj-set! m %C-N 0) (obj-set! m %C-AT (int* arg 512)) (list 0 254))
            (list 64)))
        ((int= cmd 24)
          (if (in?)
            (do (obj-set! m %C-MODE 3) (obj-set! m %C-AT (int* arg 512)) (list 0))
            (list 64)))
        (#t (list 4))))))

; The next byte of what the card has yet to answer with, or of the block
; it is reading out, or FF.
(def %card-next
  (fn (_ m)
    (def q (obj-ref m %C-Q))
    (match
      ((not (null? q)) (do (obj-set! m %C-Q (rest q)) (first q)))
      ((int= (obj-ref m %C-MODE) 2)
        ((fn (_ n)
           (obj-set! m %C-N (int+ n 1))
           (when (int= n 513) (obj-set! m %C-MODE 0))
           (if (int< n 512) (%card-byte m (int+ (obj-ref m %C-AT) n)) 255))
         (obj-ref m %C-N)))
      (#t 255))))

; The byte B has come in: the byte to send during the next.
(def %card!
  (fn (_ m b)
    (def mode (obj-ref m %C-MODE))
    (match
      ((int= mode 4)
        ((fn (_ n)
           (when (int< n 512) (ptr-set! (str->ptr (obj-ref m %CARD)) (int+ (obj-ref m %C-AT) n) b 1))
           (obj-set! m %C-N (int+ n 1))
           (if (int= n 513)
             (do (obj-set! m %C-MODE 0) (obj-set! m %C-DIRTY #t) 5)
             255))
         (obj-ref m %C-N)))
      ((int= mode 3)
        (do (when (int= b 254) (do (obj-set! m %C-MODE 4) (obj-set! m %C-N 0)))
            (%card-next m)))
      ((int= mode 1)
        (do (obj-set! m %C-CMD (pair b (obj-ref m %C-CMD)))
            (obj-set! m %C-N (int+ (obj-ref m %C-N) 1))
            (when (int= (obj-ref m %C-N) 6) (%card-do! m (List reverse (obj-ref m %C-CMD))))
            (%card-next m)))
      ((if (int= mode 0) (if (null? (obj-ref m %C-Q)) (int= (int& b 192) 64) #f) #f)
        (do (obj-set! m %C-MODE 1) (obj-set! m %C-N 1) (obj-set! m %C-CMD (list b)) 255))
      (#t (%card-next m)))))

; A whole byte has been clocked: with the card selected it is the card's,
; and what the card answers goes out next; with none, or none selected,
; the line stays high.
(def %spi!
  (fn (_ m)
    (%wr m %SR-OUT
      (if (if (null? (obj-ref m %CARD)) #t (int= (%rd m (int+ %LATCH 4)) 1)) 255
        (%card! m (%rd m %SR-IN))))))

; --- What is due at a clock -----------------------------------------------------------------

(def %due!
  (fn (_ m t)
    (unless (int< t (%rd m %TX-AT)) (%tx-sample! m t))
    (unless (int< t (%rd m %KEY-NEXT)) (%keys-up! m t))
    (unless (int< t (%rd m %TIMER-AT))
      (do (%wr m %TIMER-AT (int* (int+ (int/ t %timer-period) 1) %timer-period))
          (%wr m %TFLAG 1)
          (%line! m)))
    (unless (int< t (%rd m %RX-NEXT)) (%rx-level! m t))
    (unless (int< t (%rd m %WATCH-AT))
      (do (%wr m %WATCH-AT %never) (%rx-arm! m)))
    (unless (int< t (%rd m %UART-AT))
      (do (%wr m %UART-AT %never)
          (if (int< t (%rd m %UART-HOLD)) (%uart-arm! m)
            ((fn (_ q)
               (unless (null? q)
                 (do (obj-set! m %UART-Q (rest q)) (%uart-take! m (first q)))))
             (%q-front m %UART-Q %UART-QB)))))
    (unless (int< t (%rd m %WIRE-AT)) (%wire-in! m))))

(def %sooner (fn (_ m best i) ((fn (_ at) (if (int< at best) at best)) (%rd m i))))

(def %next
  (fn (_ m until)
    (%sooner m (%sooner m (%sooner m (%sooner m (%sooner m (%sooner m (%sooner m until
      %TX-AT) %KEY-NEXT) %TIMER-AT) %RX-NEXT) %WATCH-AT) %UART-AT) %WIRE-AT)))

; --- Running -------------------------------------------------------------------------------------

; A run's stop, by the status the processor answered: the serial line's
; fall; a watch; a whole byte clocked to the card; or a port that is not
; in the processor, which is the UART's if there is an SIO board and it is
; one of its eight, and otherwise reads FF and loses what is written.
(def %stopped!
  (fn (_ m why)
    (match ((int= why 0) ())
           ((int= why 5) (%tx-start! m))
           ((int= why 6) (do (%spi! m) (Z80 input! (%cpu m) 255)))
           ((int= why 1)
             ((fn (_ port)
                (Z80 input! (%cpu m)
                  (if (if (%sio? m) (int= (int& port 248) 200) #f) (%uart-in m (int& port 7)) 255)))
              (%rd m %PORT)))
           ((int= why 2)
             ((fn (_ port)
                (when (if (%sio? m) (int= (int& port 248) 200) #f)
                  (%uart-out! m (int& port 7) (%rd m %VALUE))))
              (%rd m %PORT)))
           ((int= why 4) (%rx-start! m))
           (#t ()))))

; Collect once the heap holds as many objects again as were live after the
; last collection: the garbage between two is never more than what lives.
(def %collect-due!
  (fn (_ m)
    (when (int< (obj-ref m %HEAP-MARK) (Heap count))
      (do (Heap collect)
          (obj-set! m %HEAP-MARK (int* (Heap count) 2))))))

; Run until the clock reaches UNTIL.  The instruction under way then runs
; to its end, so the clock may pass it by a few states.  A step stops at
; the next event, the timer's at the latest, and x collects only when
; asked: after each step the heap is collected if it has grown past the
; mark, however the run is called.
(def machine-run!
  (fn (_ m until)
    (def step (Z80 step (%cpu m)))
    (def at (obj-ref m %AT))
    ((fn (self)
       (def t (%rd m %TICK))
       (%due! m t)
       (when (int< t until)
         (do (%wr m %LIMIT (%next m until))
             (%wr m %STATUS 0)
             (%stopped! m (step at 0))
             (%collect-due! m)
             (self)))))
    (%tick m)))

; --- Reading the machine ---------------------------------------------------------------------

(def machine-tick %tick)
(def machine-hz (fn (_ m) (%rd m %HZ)))
(def machine-reg (fn (_ m name) (Z80 get (%cpu m) name)))

; The display as last written: eight segment bytes, the seven digits left
; to right and then the lamps.
(def machine-display
  (fn (_ m)
    ((fn (self c acc) (if (int< c 0) acc (self (int- c 1) (pair (%rd m (int+ %SEG c)) acc)))) 7 ())))

(provide z80mc/machine
  machine-make machine-rom machine-card machine-card-save machine-card-dirty? machine-sio? machine-bank
  machine-reset! machine-jit! machine-run!
  machine-send! machine-send-wire! machine-send-serial! machine-sending machine-take! machine-take-serial!
  machine-press! machine-key-down?
  machine-tick machine-hz machine-reg machine-read machine-display)
