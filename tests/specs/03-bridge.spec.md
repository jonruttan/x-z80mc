# The bridge's frames, state and page
@weight 1

What can be said of the bridge without a card: a WebSocket frame's first
bytes, the state it tells the watchers, and the page they are served.

## a frame's head

### a binary frame under 126 bytes: FIN and the opcode, then the length

```z80mc
(write (list (bridge-frame-head 2 0) (bridge-frame-head 2 125)))
```
---
    ((130 0) (130 125))

### from 126 the length is two more bytes, big end first

```z80mc
(write (list (bridge-frame-head 2 126) (bridge-frame-head 2 16384)))
```
---
    ((130 126 0 126) (130 126 64 0))

### a ping is opcode 9 with nothing in it

```z80mc
(write (bridge-frame-head 9 0))
```
---
    (137 0)

## the state

### is one JSON object: the rate, the watchers, the console, the quiet seconds

```z80mc
(display (bridge-status 57600 3 #t 12))
```
---
    {"baud":57600,"watchers":3,"console":true,"quiet":12}

### a free console is false, and a card not yet heard is -1

```z80mc
(display (bridge-status 9600 0 #f -1))
```
---
    {"baud":9600,"watchers":0,"console":false,"quiet":-1}

## the page

### opens its socket as wss when it was served over https

```z80mc
(write (not (null? (Str8 index-of "(location.protocol=='https:'?'wss://':'ws://')+location.host+'/socket'" page-text))))
```
---
    #t

### has nothing to type into and never sends

```z80mc
(write (list (null? (Str8 index-of "<input" page-text)) (null? (Str8 index-of "<textarea" page-text))
             (null? (Str8 index-of "ws.send" page-text))))
```
---
    (#t #t #t)

### holds no double quote and no backslash, being one string

```z80mc
(write (list (null? (Str8 index-of "\"" page-text)) (null? (Str8 index-of "\\" page-text))))
```
---
    (#t #t)

### offers the three terminals

```z80mc
(write (list (not (null? (Str8 index-of "value=ansi" page-text))) (not (null? (Str8 index-of "value=vt52" page-text)))
             (not (null? (Str8 index-of "value=adm" page-text)))))
```
---
    (#t #t #t)
