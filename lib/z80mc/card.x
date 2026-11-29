; # x-z80mc -- the Z80 Membership Card on x-lang
;
; ## z80mc/card.x -- a card's image made from files
;
; @author [Jon Ruttan](jonruttan@gmail.com)
; @copyright 2026 Jon Ruttan
; @license MIT No Attribution (MIT-0)
;
; The card the firmware's loader wants: 32 MB, a master boot record with
; one partition of type 06 from block 63, and in it a FAT16 file system,
; four blocks a cluster, two FATs and a root directory of 512 entries,
; with the files given in the root directory one after another.  The
; firmware reads the root directory alone and follows each file's chain
; of clusters, so nothing here is more than it reads.
;
; A file's name is its path's last part in capitals, eight characters and
; three, cut to fit.  Its date is 1 January 1980.
(module z80mc/card)

(import x/sys/file)
(import x/codec/bytes)
(import x/core/doors char->int int& int* int+ int- int/ int< int= int>> int->ptr mem-copy ptr->int ptr-set! str->ptr str-byte-len str-byte-ref str-make)

(def %fail (fn (_ what) (Err raise (lit zmc) what ())))

(def %block 512)
(def %blocks 65536)       ; the card
(def %base 63)            ; where the partition starts
(def %per-cluster 4)
(def %reserved 1)
(def %fats 2)
(def %entries 512)
(def %root-blocks (int/ (int* %entries 32) %block))
(def %part (int- %blocks %base))

; Blocks a FAT: the least that hold an entry for every cluster left once
; the FATs themselves are taken out.
(def %fat-blocks
  ((fn (self n)
     ((fn (_ need) (if (int< n need) (self need) n))
      (int/ (int+ (int* (int+ (int/ (int- %part (int+ %reserved (int+ (int* %fats n) %root-blocks))) %per-cluster) 2) 2)
                  (int- %block 1))
            %block)))
   1))
(def %clusters (int/ (int- %part (int+ %reserved (int+ (int* %fats %fat-blocks) %root-blocks))) %per-cluster))

(def %fat-at (int* (int+ %base %reserved) %block))
(def %root-at (int+ %fat-at (int* (int* %fats %fat-blocks) %block)))
(def %data-at (int+ %root-at (int* %root-blocks %block)))
(def %cluster-bytes (int* %per-cluster %block))

; Bytes, little end first, into IMG at AT.
(def %b! (fn (_ img at v) (ptr-set! (str->ptr img) at (int& v 255) 1)))
(def %w! (fn (_ img at v) (do (%b! img at v) (%b! img (int+ at 1) (int>> v 8)))))
(def %l! (fn (_ img at v) (do (%w! img at v) (%w! img (int+ at 2) (int>> v 16)))))
(def %bytes! (fn (self img at l) (unless (null? l) (do (%b! img at (first l)) (self img (int+ at 1) (rest l))))))
(def %text!
  (fn (_ img at s)
    ((fn (self i) (when (int< i (str-byte-len s)) (do (%b! img (int+ at i) (char->int (str-byte-ref s i))) (self (int+ i 1))))) 0)))

; S cut or padded with spaces to N characters.
(def %fit
  (fn (_ s n)
    (if (int< (Str8 length s) n)
      (Str8 append s (Str8 sub 0 (int- n (Str8 length s)) "           "))
      (Str8 sub 0 n s))))

; The eleven characters a directory entry names PATH's file by.
(def card-name
  (fn (_ path)
    (def slash (Str8 last-index-of "/" path))
    (def base (Str8 upcase (if (null? slash) path (Str8 sub (int+ slash 1) (int- (Str8 length path) (int+ slash 1)) path))))
    (def dot (Str8 index-of "." base))
    (if (null? dot) (%fit base 11)
      (Str8 append (%fit (Str8 sub 0 dot base) 8)
                   (%fit (Str8 sub (int+ dot 1) (int- (Str8 length base) (int+ dot 1)) base) 3)))))

; The image: (IMAGE . LENGTH), as zmc/machine's machine-card answers one.
; FILES is a list of (NAME BYTES LENGTH), NAME eleven characters.
(def card-make
  (fn (_ files)
    (def size (int* %blocks %block))
    (def img (first (Bytes zeros size)))
    (def part-at (int* %base %block))
    ; The master boot record: one active partition, type 06.
    (%bytes! img 446 (list 128 1 1 0 6 254 255 255))
    (%l! img 454 %base)
    (%l! img 458 %part)
    (%w! img 510 43605)
    ; The partition's boot record.
    (%bytes! img part-at (list 235 60 144))
    (%text! img (int+ part-at 3) "MSDOS5.0")
    (%w! img (int+ part-at 11) %block)
    (%b! img (int+ part-at 13) %per-cluster)
    (%w! img (int+ part-at 14) %reserved)
    (%b! img (int+ part-at 16) %fats)
    (%w! img (int+ part-at 17) %entries)
    (%w! img (int+ part-at 19) 0)
    (%b! img (int+ part-at 21) 248)
    (%w! img (int+ part-at 22) %fat-blocks)
    (%w! img (int+ part-at 24) 63)
    (%w! img (int+ part-at 26) 255)
    (%l! img (int+ part-at 28) %base)
    (%l! img (int+ part-at 32) %part)
    (%b! img (int+ part-at 36) 128)
    (%b! img (int+ part-at 38) 41)
    (%text! img (int+ part-at 39) "ZMC1")
    (%text! img (int+ part-at 43) "Z80MC      ")
    (%text! img (int+ part-at 54) "FAT16   ")
    (%w! img (int+ part-at 510) 43605)
    ; A FAT's first two entries are the media's.
    (%w! img %fat-at 65528)
    (%w! img (int+ %fat-at 2) 65535)
    ; Each file: its entry, its chain, its bytes.
    ((fn (self l n cluster)
       (unless (null? l)
         (do (def f (first l))
             (def len (List ref 2 f))
             (def count ((fn (_ c) (if (int< c 1) 1 c)) (int/ (int+ len (int- %cluster-bytes 1)) %cluster-bytes)))
             (when (int< %entries (int+ n 1)) (%fail "a card's root directory holds 512 files"))
             (when (int< %clusters (int+ (int- cluster 2) count)) (%fail "the files do not fit on a 32 MB card"))
             (def entry (int+ %root-at (int* n 32)))
             (%text! img entry (%fit (first f) 11))
             (%b! img (int+ entry 11) 32)
             (%w! img (int+ entry 24) 33)
             (%w! img (int+ entry 26) (if (int= len 0) 0 cluster))
             (%l! img (int+ entry 28) len)
             ((fn (chain i)
                (when (int< i count)
                  (do (%w! img (int+ %fat-at (int* (int+ cluster i) 2))
                        (if (int= i (int- count 1)) 65535 (int+ cluster (int+ i 1))))
                      (chain (int+ i 1)))))
              0)
             (when (int< 0 len)
               (mem-copy (int->ptr (int+ (ptr->int (str->ptr img)) (int+ %data-at (int* (int- cluster 2) %cluster-bytes))))
                         (str->ptr (List ref 1 f)) len))
             (self (rest l) (int+ n 1) (int+ cluster count)))))
     files 0 2)
    ; The second FAT is the first again.
    (mem-copy (int->ptr (int+ (ptr->int (str->ptr img)) (int+ %fat-at (int* %fat-blocks %block))))
              (int->ptr (int+ (ptr->int (str->ptr img)) %fat-at))
              (int* %fat-blocks %block))
    (pair img size)))

; The file at PATH as card-make takes one: (NAME BYTES LENGTH).
(def card-file
  (fn (_ path)
    (def size (Assoc get (lit size) (File stat path)))
    (def buf (str-make (if (int< size 1) 1 size)))
    (def fd (File open path (lit rdonly)))
    (def n (File read fd buf size))
    (File close fd)
    (unless (int= n size) (%fail (Str8 append "could not read " path)))
    (list (card-name path) buf size)))

; A card holding the files at PATHS, written to the file at IMAGE: its
; length.
(def card-write
  (fn (_ image paths)
    (def card (card-make (List map card-file paths)))
    (def fd (File open image (list (lit wronly) (lit creat) (lit trunc))))
    (def n (File write fd (first card) (rest card)))
    (File close fd)
    (unless (int= n (rest card)) (%fail (Str8 append "could not write " image)))
    n))

(provide z80mc/card card-make card-name card-file card-write)
