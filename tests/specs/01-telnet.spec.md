# The console's telnet
@weight 1

z80mc/telnet: what the server offers, what is taken out of the client's
bytes, and what is doubled on the way back.

## the offer

### IAC WILL ECHO, IAC WILL SUPPRESS-GO-AHEAD

```z80mc
(write telnet-hello)
```
---
    (255 251 1 255 251 3)

## from the client

### plain bytes pass, and the state stays at data

```z80mc
(write (telnet-read 0 (list 100 105 114)))
```
---
    (0 100 105 114)

### Enter as CR NUL and as CR LF is one CR

```z80mc
(write (list (rest (telnet-read 0 (list 97 13 0 98)))
             (rest (telnet-read 0 (list 97 13 10 98)))))
```
---
    ((97 13 98) (97 13 98))

### a CR ending one read drops the NUL that starts the next

```z80mc
(write (list (telnet-read 0 (list 97 13)) (telnet-read 5 (list 0 98))))
```
---
    ((5 97 13) (0 98))

### option talk is three bytes taken out: IAC DO ECHO, IAC WONT 3

```z80mc
(write (telnet-read 0 (list 104 255 253 1 105 255 252 3)))
```
---
    (0 104 105)

### a command that straddles two reads

```z80mc
(write (list (telnet-read 0 (list 104 255)) (telnet-read 1 (list 253)) (telnet-read 2 (list 1 105))))
```
---
    ((1 104) (2) (0 105))

### a subnegotiation is dropped to its IAC SE, a 255 inside it too

```z80mc
(write (telnet-read 0 (list 255 250 31 0 80 255 255 0 24 255 240 120)))
```
---
    (0 120)

### a doubled 255 is one byte of data; a two-byte command is dropped

```z80mc
(write (list (telnet-read 0 (list 255 255 65)) (telnet-read 0 (list 255 241 65))))
```
---
    ((0 255 65) (0 65))

## to the client

### a data byte 255 is sent twice

```z80mc
(write (telnet-escape (list 1 255 2 255 255)))
```
---
    (1 255 255 2 255 255 255 255)

