# The console: what the machine sends, on standard output
@weight 1

z80mc/console writes the machine's bytes to standard output as
themselves, as a binary transfer over the serial line needs.  Each spec
points standard output at a pipe for the drain and reads the pipe back.

## bytes out

### 00, 10, 80, FE and FF reach standard output as themselves

`LD A,00; OUT (C8),A`, and the same for 10, 80, FE and FF, then `HALT`,
with the SIO board, whose UART sends each byte at once.  A NUL does not
end the write, and a byte from 80 up is one byte, not two.

```x
(do (def m (spec-sio-machine "3e00d3c83e10d3c83e80d3c83efed3c83effd3c876" ()))
  (machine-run! m 120)
  (def p (Sys pipe))
  (Sys dup2 1 63)
  (Sys dup2 (rest p) 1)
  (def out (console-drain! m))
  (Sys dup2 63 1)
  (Sys close 63)
  (Sys close (rest p))
  (def got (Sys fd-read (first p) 64))
  (Sys close (first p))
  (list out got))
```
---
    ((0 16 128 254 255) (0 16 128 254 255))

### nothing sent, nothing written

```x
(do (def m (spec-sio-machine "76" ()))
  (machine-run! m 10)
  (def p (Sys pipe))
  (Sys dup2 1 63)
  (Sys dup2 (rest p) 1)
  (def out (console-drain! m))
  (Sys dup2 63 1)
  (Sys close 63)
  (Sys close (rest p))
  (def got (Sys fd-read (first p) 64))
  (Sys close (first p))
  (list out got))
```
---
    (() ())
