# The output a newcomer is shown
@weight 1

z80mc/ring: the last bytes the card sent.

## keeping

### a new ring keeps nothing

```z80mc
(def ring-1 (ring-make 4))
(write (list (ring-count ring-1) (spec-kept ring-1)))
```
---
    (0 ())

### bytes are kept in order

```z80mc
(def ring-2 (ring-make 4))
(ring-put! ring-2 (spec-str (list 1 2 3)) 3)
(write (list (ring-count ring-2) (spec-kept ring-2)))
```
---
    (3 (1 2 3))

### past its size the oldest go, across writes

```z80mc
(def ring-3 (ring-make 4))
(ring-put! ring-3 (spec-str (list 1 2 3)) 3)
(ring-put! ring-3 (spec-str (list 4 5 6)) 3)
(write (list (ring-count ring-3) (spec-kept ring-3)))
```
---
    (4 (3 4 5 6))

### one write longer than the ring leaves its last bytes

```z80mc
(def ring-4 (ring-make 4))
(ring-put! ring-4 (spec-str (list 1 2 3 4 5 6 7 8 9)) 9)
(write (spec-kept ring-4))
```
---
    (6 7 8 9)

### a zero byte and a 255 are kept as they came

```z80mc
(def ring-5 (ring-make 4))
(ring-put! ring-5 (spec-str (list 0 255 0)) 3)
(write (spec-kept ring-5))
```
---
    (0 255 0)
