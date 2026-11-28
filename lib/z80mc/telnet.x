; # x-z80mc -- the Z80 Membership Card on the network, on x-lang
;
; ## z80mc/telnet.x -- the console's telnet
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; As much of telnet (RFC 854) as a console needs.  The server offers to echo
; and to suppress go-ahead, which puts a client into sending each key as it
; is typed.  From the client, commands and option talk are taken out, a
; doubled 255 is one byte of data, and Enter's CR NUL or CR LF is CR.  To the
; client, a data byte 255 is sent twice.
;
; The reading keeps a state between calls, as a command can straddle two
; reads:
;   0 data          1 after IAC      2 an option's byte is due
;   3 in a subnegotiation            4 after IAC in one       5 after CR

(module z80mc/telnet)

; IAC WILL ECHO, IAC WILL SUPPRESS-GO-AHEAD.
(def telnet-hello (list 255 251 1 255 251 3))

(def %back (fn (_ l) (let go ((l l) (out ())) (if (null? l) out (go (rest l) (pair (first l) out))))))

(def telnet-read
  (fn (_ state bytes)
    (let go ((l bytes) (s state) (acc ()))
      (if (null? l)
        (pair s (%back acc))
        (let ((b (first l)) (more (rest l)))
          (match
            ((= s 1) (match ((= b 255) (go more 0 (pair 255 acc)))
                            ((= b 250) (go more 3 acc))
                            ((and (>= b 251) (<= b 254)) (go more 2 acc))
                            (#t (go more 0 acc))))
            ((= s 2) (go more 0 acc))
            ((= s 3) (go more (if (= b 255) 4 3) acc))
            ((= s 4) (go more (if (= b 240) 0 3) acc))
            ((= b 255) (go more 1 acc))
            ((and (= s 5) (or (= b 0) (= b 10))) (go more 0 acc))
            ((= b 13) (go more 5 (pair 13 acc)))
            (#t (go more 0 (pair b acc)))))))))

(def telnet-escape
  (fn (_ bytes)
    (let go ((l bytes) (acc ()))
      (if (null? l)
        (%back acc)
        (go (rest l) (if (= (first l) 255) (pair 255 (pair 255 acc)) (pair (first l) acc)))))))

(provide z80mc/telnet telnet-hello telnet-read telnet-escape)
