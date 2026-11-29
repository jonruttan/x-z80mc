# The command line
@weight 1

z80mc/cli: the options, declared once to Opts.

## settings

### only the device has no default

```z80mc
(write (z80mc-settings (Opts parse z80mc-options (list "-D" "/dev/ttyUSB0"))))
```
---
    (('device . "/dev/ttyUSB0") ('bauds 9600) ('host . "127.0.0.1") ('web-port . 8080) ('console-port . 2323) ('keep . 16384))

### each option, short and long

```z80mc
(write (z80mc-settings (Opts parse z80mc-options
         (list "--device=/dev/ttyACM0" "-b" "38400" "-l" "10.0.0.5" "-w" "8000" "--console-port=23" "-k" "4096"))))
```
---
    (('device . "/dev/ttyACM0") ('bauds 38400) ('host . "10.0.0.5") ('web-port . 8000) ('console-port . 23) ('keep . 4096))

### no device, a baud that is not a number, a port past 65535, nothing to keep

```z80mc
(write (list (z80mc-settings (Opts parse z80mc-options ()))
             (z80mc-settings (Opts parse z80mc-options (list "-D" "d" "-b" "fast")))
             (z80mc-settings (Opts parse z80mc-options (list "-D" "d" "-w" "70000")))
             (z80mc-settings (Opts parse z80mc-options (list "-D" "d" "-k" "0")))))
```
---
    ((('error . "-D names the serial device the card is on")) (('error . "-b takes baud rates, as 9600 or 9600,57600")) (('error . "-w takes a port, 0 to 65535")) (('error . "-k takes a number of bytes, 1 or more")))

### several rates: the first to start at, the rest followed to

```z80mc
(write (list (Assoc get 'bauds (z80mc-settings (Opts parse z80mc-options (list "-D" "d" "-b" "9600,57600"))))
             (z80mc-settings (Opts parse z80mc-options (list "-D" "d" "-b" "9600,,57600")))
             (z80mc-settings (Opts parse z80mc-options (list "-D" "d" "-b" "9600,")))))
```
---
    ((9600 57600) (('error . "-b takes baud rates, as 9600 or 9600,57600")) (('error . "-b takes baud rates, as 9600 or 9600,57600")))

## what the main answers

### -V, an unknown option, an operand, no device

```z80mc
(write (list (z80mc-main (list "-V")) (z80mc-main (list "--zap")) (z80mc-main (list "-D" "d" "now")) (z80mc-main ())))
```
---
    (0 2 2 2)
