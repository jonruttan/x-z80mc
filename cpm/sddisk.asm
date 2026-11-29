; sddisk -- the disk images on the SD card.
;
;	sddisk			the images, their sizes, the drives holding them
;	sddisk dir disk-c	the files inside DISK-C.BIN, no drive needed
;	sddisk new games	make GAMES.BIN, an empty disk the size of the
;				default drive's
;
; For the Z80 Membership Card's CP/M 2.2 (ZMC ROM v1.5, loader Z80MC_GO).
; An image is a file with the type BIN in the root directory of the
; card's FAT16 partition.  The ROM reads such files and cannot make one:
; "new" writes the directory entry and the cluster chain itself, through
; the ROM's sector buffer.

		INCLUDE	zmc.inc

		ORG	0100H

START:		LD	SP,HSTACK
		CALL	INIT
		LD	DE,MNOSYS
		JP	Z,FAIL

		LD	A,(FCB1+1)
		CP	' '
		JP	Z,LIST
		LD	DE,WLIST
		CALL	WORD
		JP	Z,LIST
		LD	DE,WDIR
		CALL	WORD
		JP	Z,VIEW
		LD	DE,WNEW
		CALL	WORD
		JP	Z,NEW
		LD	DE,MUSAGE
		JP	FAIL

; Z when the first argument is the 8 characters at DE.
WORD:		LD	HL,FCB1+1
		LD	B,8
WORD1:		LD	A,(DE)
		CP	(HL)
		RET	NZ
		INC	HL
		INC	DE
		DJNZ	WORD1
		RET

; HIMG = a file block named by the second argument, .BIN when no type.
IMGNAME:	LD	A,(FCB2+1)
		CP	' '
		LD	DE,MUSAGE
		JP	Z,FAIL
		LD	HL,FCB2+1
		CALL	WILD
		LD	DE,MBADNAME
		JP	Z,FAIL
		LD	HL,FCB2+9
		CALL	DEFBIN
		XOR	A
		LD	(HIMG),A
		LD	HL,FCB2+1
		LD	DE,HIMG+SB_NAME
		LD	BC,11
		LDIR
		RET

; ---------------------------------------------------------------------
; list: every BIN file of the root directory.

LIST:		CALL	DIRFIRST
LIST1:		JP	C,0
		LD	A,(HL)
		OR	A
		JP	Z,0		;the directory's end
		CP	0E5H
		JR	Z,LIST2		;deleted
		PUSH	HL
		POP	IX
		LD	A,(IX+11)
		AND	1AH
		JR	NZ,LIST2	;hidden, a label, a directory, a long name's part
		LD	A,(IX+8)
		CP	'B'
		JR	NZ,LIST2
		LD	A,(IX+9)
		CP	'I'
		JR	NZ,LIST2
		LD	A,(IX+10)
		CP	'N'
		JR	NZ,LIST2
		PUSH	HL
		CALL	PUTNAME
		LD	A,14
		CALL	TAB
		POP	HL
		PUSH	HL
		LD	DE,29
		ADD	HL,DE
		CALL	PUTK
		POP	HL
		CALL	WHERE
		CALL	CRLF
LIST2:		CALL	DIRNEXT
		JR	LIST1

; " B:" for each drive holding the image named at HL.
WHERE:		LD	(WNAME),HL
		XOR	A
WHERE1:		LD	(SCAN),A
		CALL	BLOCK
		LD	A,(HL)
		OR	A
		JR	Z,WHERE3
		INC	HL
		LD	DE,(WNAME)
		LD	B,11
WHERE2:		LD	A,(DE)
		CP	(HL)
		JR	NZ,WHERE3
		INC	HL
		INC	DE
		DJNZ	WHERE2
		LD	A,' '
		CALL	PUTC
		LD	A,(SCAN)
		ADD	A,'A'
		CALL	PUTC
		LD	A,':'
		CALL	PUTC
WHERE3:		LD	A,(SCAN)
		INC	A
		CP	NDRIVES
		JR	NZ,WHERE1
		RET

; ---------------------------------------------------------------------
; The root directory, an entry at a time.  HL = the entry, in the sector
; buffer; CY past the last.  Nothing else may read the card in between.

DIRFIRST:	LD	HL,DIR_SECTOR
		LD	DE,DSEC
		LD	BC,4
		LDIR
		LD	HL,(ROOTDIR_SIZE)
		LD	(DLEFT),HL
		JR	DIRLOAD
DIRNEXT:	LD	HL,(DLEFT)
		DEC	HL
		LD	(DLEFT),HL
		LD	A,H
		OR	L
		SCF
		RET	Z
		LD	HL,(DPTR)
		LD	DE,32
		ADD	HL,DE
		LD	(DPTR),HL
		LD	A,H
		CP	(SD_RAM_BUFFER+512)/256
		JR	NZ,DIRHERE
		LD	HL,DSEC
		CALL	INC32
DIRLOAD:	LD	HL,DSEC
		CALL	LOAD32
		CALL	READSEC
		LD	HL,SD_RAM_BUFFER
		LD	(DPTR),HL
DIRHERE:	LD	HL,(DPTR)
		OR	A
		RET

; ---------------------------------------------------------------------
; dir: the CP/M directory inside an image.

VIEW:		CALL	IMGNAME
		LD	HL,HIMG
		CALL	OPEN
		LD	DE,MNOFILE
		JP	Z,FAIL
		LD	HL,HIMG+SB_SIZE
		CALL	FINDDPB
		JP	C,FAIL

; The directory starts on the first track past the reserved ones, and
; holds DRM + 1 entries of 32 bytes.
		LD	DE,(HDPB+13)	;reserved tracks
		LD	BC,(HDPB)	;records a track
		CALL	MUL16
		LD	A,L		;four records a card sector
		AND	3
		LD	D,A
		LD	E,0
		SRL	D
		RR	E		;* 128
		SRL	H
		RR	L
		SRL	H
		RR	L
		LD	(VSEC),HL
		LD	HL,SD_RAM_BUFFER
		ADD	HL,DE
		LD	(VPTR),HL
		LD	HL,(HDPB+7)
		INC	HL
		LD	(VLEFT),HL
		CALL	VLOAD

VIEW1:		LD	HL,(VPTR)
		LD	A,(HL)
		CP	16
		JR	NC,VIEW3	;unused, or no user's file
		PUSH	HL
		POP	IX
		LD	A,(HDPB+4)	;a file's first entry: extent 0
		CP	(IX+12)
		JR	C,VIEW3
		LD	A,(IX+14)
		OR	A
		JR	NZ,VIEW3
		INC	HL
		LD	B,8
		CALL	PUTM
		LD	A,' '
		CALL	PUTC
		LD	B,3
		CALL	PUTM
		LD	A,1
		LD	(VANY),A
		LD	A,(COL)
		CP	60
		JR	C,VIEW2
		CALL	CRLF
		JR	VIEW3
VIEW2:		ADD	A,3
		CALL	TAB
VIEW3:		LD	HL,(VLEFT)
		DEC	HL
		LD	(VLEFT),HL
		LD	A,H
		OR	L
		JR	Z,VIEW4
		LD	HL,(VPTR)
		LD	DE,32
		ADD	HL,DE
		LD	(VPTR),HL
		LD	A,H
		CP	(SD_RAM_BUFFER+512)/256
		JR	NZ,VIEW1
		LD	HL,(VSEC)
		INC	HL
		LD	(VSEC),HL
		CALL	VLOAD
		LD	HL,SD_RAM_BUFFER
		LD	(VPTR),HL
		JR	VIEW1

VIEW4:		LD	A,(COL)
		OR	A
		CALL	NZ,CRLF
		LD	A,(VANY)
		OR	A
		JP	NZ,0
		LD	DE,MEMPTY
		CALL	PUTS
		JP	0

; The image's sector VSEC into the buffer.
VLOAD:		LD	HL,HIMG
		LD	(FCB_PTR),HL
		LD	HL,(VSEC)
		LD	(LOGICAL_SEC),HL
		LD	IY,VDISK_READ
		JP	HSHIM

; B characters at HL, their attribute bits off.
PUTM:		LD	A,(HL)
		INC	HL
		AND	7FH
		CALL	PUTC
		DJNZ	PUTM
		RET

; HL = DE * BC.
MUL16:		LD	HL,0
		LD	A,16
MUL161:		ADD	HL,HL
		EX	DE,HL
		ADD	HL,HL
		EX	DE,HL
		JR	NC,MUL162
		ADD	HL,BC
MUL162:		DEC	A
		JR	NZ,MUL161
		RET

; ---------------------------------------------------------------------
; new: an empty image the size of the default drive's.

NEW:		CALL	IMGNAME
		LD	HL,HIMG
		CALL	OPEN
		LD	DE,MEXISTS
		JP	NZ,FAIL

		LD	DE,MNODRIVE
		LD	A,(CURDRV)
		CP	NDRIVES
		JP	NC,FAIL
		CALL	BLOCK
		LD	A,(HL)
		OR	A
		LD	DE,MNODRIVE
		JP	Z,FAIL
		LD	DE,SB_SIZE
		ADD	HL,DE
		LD	DE,SIZE
		LD	BC,4
		LDIR

; Card sectors: the size over 512, a part sector counted.
		LD	HL,(SIZE+1)
		LD	A,(SIZE+3)
		SRL	A
		RR	H
		RR	L
		LD	B,A
		LD	A,(SIZE)
		JR	C,NEW1
		OR	A
		JR	Z,NEW2
NEW1:		INC	HL
NEW2:		LD	A,B
		OR	A
		LD	DE,MBIG
		JP	NZ,FAIL
		LD	(NSECT),HL

; Sectors a cluster is a power of two: SHIFT is which.
		LD	A,(SEC_PER_CLUS)
		OR	A
		LD	DE,MFAT
		JP	Z,FAIL
		LD	B,0
NEW3:		RRCA
		JR	C,NEW4
		INC	B
		JR	NEW3
NEW4:		LD	A,B
		LD	(SHIFT),A

; Clusters: the sectors over a cluster's, a part cluster counted.
		LD	A,(SEC_PER_CLUS)
		DEC	A
		LD	E,A
		LD	D,0
		LD	HL,(NSECT)
		ADD	HL,DE
		LD	A,0
		ADC	A,0
		LD	C,A
		LD	A,(SHIFT)
		OR	A
		JR	Z,NEW6
		LD	B,A
NEW5:		SRL	C
		RR	H
		RR	L
		DJNZ	NEW5
NEW6:		LD	(NCLUS),HL

; The last cluster's number: the sectors past the data's start, over a
; cluster's, plus one (the first cluster is number 2).
		LD	HL,DATASTART
		LD	DE,T32
		LD	BC,4
		LDIR
		LD	HL,T32
		LD	DE,SD_PART_BASE
		CALL	SUB32
		LD	HL,FILESYS_SEC
		LD	DE,U32
		LD	BC,4
		LDIR
		LD	HL,U32
		LD	DE,T32
		CALL	SUB32
		LD	A,(SHIFT)
		OR	A
		JR	Z,NEW8
		LD	B,A
NEW7:		LD	HL,U32+3
		SRL	(HL)
		DEC	HL
		RR	(HL)
		DEC	HL
		RR	(HL)
		DEC	HL
		RR	(HL)
		DJNZ	NEW7
NEW8:		LD	HL,(U32)
		INC	HL
		LD	(MAXC),HL

; Before anything is written: this program's reckoning of the card must
; find the default drive's image where the ROM finds it, and find its
; first cluster taken.
		LD	A,(CURDRV)
		CALL	BLOCK
		PUSH	HL
		LD	(FCB_PTR),HL
		LD	HL,0
		LD	(LOGICAL_SEC),HL
		LD	IY,VDISK_READ
		CALL	HSHIM
		POP	HL
		LD	DE,12
		ADD	HL,DE
		LD	E,(HL)
		INC	HL
		LD	D,(HL)
		LD	(CLUS),DE
		CALL	CLUSSEC
		LD	HL,FSEC
		LD	DE,SEC_PTR
		LD	B,4
NEW81:		LD	A,(DE)
		CP	(HL)
		JR	NZ,NEW82
		INC	HL
		INC	DE
		DJNZ	NEW81
NEW82:		LD	DE,MLAYOUT
		JP	NZ,FAIL
		CALL	GETFAT
		LD	A,D
		OR	E
		LD	DE,MLAYOUT
		JP	Z,FAIL

; A free directory entry: never used, or deleted.
		CALL	DIRFIRST
NEW9:		LD	DE,MDIRFULL
		JP	C,FAIL
		LD	A,(HL)
		OR	A
		JR	Z,NEW10
		CP	0E5H
		JR	Z,NEW10
		CALL	DIRNEXT
		JR	NEW9
NEW10:		LD	(EPTR),HL
		LD	HL,DSEC
		LD	DE,ESEC
		LD	BC,4
		LDIR

; Enough free clusters, before any is taken.
		LD	HL,0
		LD	(COUNT),HL
		LD	HL,2
NEW11:		LD	(CLUS),HL
		CALL	GETFAT
		LD	A,D
		OR	E
		JR	NZ,NEW12
		LD	HL,(COUNT)
		INC	HL
		LD	(COUNT),HL
		LD	DE,(NCLUS)
		OR	A
		SBC	HL,DE
		JR	Z,NEW13
NEW12:		LD	HL,(CLUS)
		LD	DE,(MAXC)
		OR	A
		SBC	HL,DE
		LD	DE,MFULL
		JP	Z,FAIL
		LD	HL,(CLUS)
		INC	HL
		JR	NEW11

; Take them: each free cluster is linked from the one taken before it,
; the last marked as the chain's end.
NEW13:		LD	HL,0
		LD	(COUNT),HL
		LD	(PREV),HL
		LD	HL,2
NEW14:		LD	(CLUS),HL
		CALL	GETFAT
		LD	A,D
		OR	E
		JR	NZ,NEW17
		LD	HL,(PREV)
		LD	A,H
		OR	L
		JR	NZ,NEW15
		LD	HL,(CLUS)
		LD	(FIRST),HL
		JR	NEW16
NEW15:		LD	DE,(CLUS)
		CALL	SETFAT
NEW16:		LD	HL,(CLUS)
		LD	(PREV),HL
		LD	HL,(COUNT)
		INC	HL
		LD	(COUNT),HL
		LD	DE,(NCLUS)
		OR	A
		SBC	HL,DE
		JR	Z,NEW18
NEW17:		LD	HL,(CLUS)
		INC	HL
		JR	NEW14
NEW18:		LD	HL,(PREV)
		LD	DE,0FFFFH
		CALL	SETFAT

; Fill the chain's sectors with E5, an empty CP/M directory's byte.  A
; sector is read, changed in the buffer and marked; the ROM writes it
; when the next is read.
		LD	HL,(FIRST)
		LD	(CLUS),HL
		LD	HL,(NSECT)
		LD	(LEFT),HL
NEW19:		CALL	CLUSSEC
		LD	A,(SEC_PER_CLUS)
		LD	(INCLUS),A
NEW22:		LD	HL,FSEC
		CALL	LOAD32
		CALL	READSEC
		LD	HL,SD_RAM_BUFFER
		LD	(HL),0E5H
		LD	DE,SD_RAM_BUFFER+1
		LD	BC,511
		LDIR
		LD	A,0FFH
		LD	(DIRTY_DATA),A
		LD	HL,(LEFT)
		DEC	HL
		LD	(LEFT),HL
		LD	A,H
		OR	L
		JR	Z,NEW23
		LD	HL,FSEC
		CALL	INC32
		LD	HL,INCLUS
		DEC	(HL)
		JR	NZ,NEW22
		LD	A,'.'
		CALL	PUTC
		CALL	GETFAT
		LD	(CLUS),DE
		JR	NEW19

; The directory entry last: until it is written the card has no such file.
NEW23:		LD	HL,ESEC
		CALL	LOAD32
		CALL	READSEC
		LD	DE,(EPTR)
		LD	HL,HIMG+SB_NAME
		LD	BC,11
		LDIR
		LD	A,20H		;archive
		LD	(DE),A
		INC	DE
		LD	B,14		;no times, no dates
		XOR	A
NEW24:		LD	(DE),A
		INC	DE
		DJNZ	NEW24
		LD	HL,FIRST
		LDI
		LDI
		LD	HL,SIZE
		LD	BC,4
		LDIR
		LD	A,0FFH
		LD	(DIRTY_DATA),A
		LD	HL,SD_PART_BASE	;reading another sector writes this one
		CALL	LOAD32
		CALL	READSEC

		LD	A,(COL)
		OR	A
		CALL	NZ,CRLF
		LD	HL,HIMG+SB_NAME
		CALL	PUTNAME
		LD	A,' '
		CALL	PUTC
		LD	HL,SIZE+1
		CALL	PUTK
		CALL	CRLF
		JP	0

; ---------------------------------------------------------------------
; The FAT: 256 entries of two bytes a sector, FAT_COPIES copies.

; DE = the entry of cluster CLUS.
GETFAT:		LD	HL,(CLUS)
		XOR	A
		CALL	FATSEC
		LD	E,(HL)
		INC	HL
		LD	D,(HL)
		RET

; The entry of cluster HL becomes DE, in every copy.
SETFAT:		LD	(SCLUS),HL
		LD	(SVAL),DE
		XOR	A
SETFAT1:	LD	(SCOPY),A
		LD	HL,(SCLUS)
		CALL	FATSEC
		LD	DE,(SVAL)
		LD	(HL),E
		INC	HL
		LD	(HL),D
		LD	A,0FFH
		LD	(DIRTY_DATA),A
		LD	A,(SCOPY)
		INC	A
		LD	HL,FAT_COPIES
		CP	(HL)
		JR	C,SETFAT1
		RET

; Read copy A's sector for cluster HL.  HL = the entry's address.
FATSEC:		PUSH	HL
		LD	L,H
		LD	H,0
		OR	A
		JR	Z,FATSEC2
		LD	B,A
		LD	DE,(SEC_PER_FAT)
FATSEC1:	ADD	HL,DE
		DJNZ	FATSEC1
FATSEC2:	LD	DE,(FAT1START)
		ADD	HL,DE
		EX	DE,HL
		LD	HL,(FAT1START+2)
		LD	BC,0
		ADC	HL,BC
		LD	B,H
		LD	C,L
		CALL	READSEC
		POP	HL
		LD	H,0
		ADD	HL,HL
		LD	DE,SD_RAM_BUFFER
		ADD	HL,DE
		RET

; ---------------------------------------------------------------------

; FSEC = the first sector of cluster CLUS.
CLUSSEC:	LD	HL,(CLUS)
		DEC	HL
		DEC	HL
		LD	(FSEC),HL
		LD	HL,0
		LD	(FSEC+2),HL
		LD	A,(SHIFT)
		OR	A
		JR	Z,CLUSSEC2
		LD	B,A
CLUSSEC1:	LD	HL,FSEC
		SLA	(HL)
		INC	HL
		RL	(HL)
		INC	HL
		RL	(HL)
		INC	HL
		RL	(HL)
		DJNZ	CLUSSEC1
CLUSSEC2:	LD	HL,FSEC
		LD	DE,DATASTART
		JP	ADD32

; Card sector BCDE into the buffer.
READSEC:	LD	IY,VSD_READ_SEC
		JP	HSHIM

; BCDE = the 4 bytes at HL.
LOAD32:		LD	E,(HL)
		INC	HL
		LD	D,(HL)
		INC	HL
		LD	C,(HL)
		INC	HL
		LD	B,(HL)
		RET

; The 4 bytes at HL, plus one.
INC32:		INC	(HL)
		RET	NZ
		INC	HL
		INC	(HL)
		RET	NZ
		INC	HL
		INC	(HL)
		RET	NZ
		INC	HL
		INC	(HL)
		RET

; The 4 bytes at HL, plus or less the 4 at DE.
ADD32:		LD	B,4
		OR	A
ADD321:		LD	A,(DE)
		ADC	A,(HL)
		LD	(HL),A
		INC	HL
		INC	DE
		DJNZ	ADD321
		RET
SUB32:		LD	B,4
		OR	A
SUB321:		LD	A,(DE)
		LD	C,A
		LD	A,(HL)
		SBC	A,C
		LD	(HL),A
		INC	HL
		INC	DE
		DJNZ	SUB321
		RET

FAIL:		PUSH	DE
		LD	A,(COL)
		OR	A
		CALL	NZ,CRLF
		LD	DE,MSDDISK
		CALL	PUTS
		POP	DE
		CALL	PUTS
		JP	0

MSDDISK:	DB	"sddisk: $"
MUSAGE:		DB	"sddisk [list] | dir IMAGE | new IMAGE",13,10,"$"
MEMPTY:		DB	"no files",13,10,"$"
MEXISTS:	DB	"the SD card has that image already",13,10,"$"
MNODRIVE:	DB	"the default drive holds no image to take the size from",13,10,"$"
MBIG:		DB	"an image that size is past what the ROM reads",13,10,"$"
MFAT:		DB	"the SD card's FAT was not read",13,10,"$"
MLAYOUT:	DB	"the SD card is not laid out as reckoned; nothing written",13,10,"$"
MDIRFULL:	DB	"the SD card's directory is full",13,10,"$"
MFULL:		DB	"the SD card has no room for it",13,10,"$"

WLIST:		DB	"LIST    "
WDIR:		DB	"DIR     "
WNEW:		DB	"NEW     "

		INCLUDE	zmclib.inc

VANY:		DB	0

SCAN:		DS	1
WNAME:		DS	2
DSEC:		DS	4		;the directory sector in the buffer
DPTR:		DS	2		;the entry in it
DLEFT:		DS	2		;entries not yet seen
VSEC:		DS	2
VPTR:		DS	2
VLEFT:		DS	2
SIZE:		DS	4		;the new image's bytes
NSECT:		DS	2		;its card sectors
NCLUS:		DS	2		;its clusters
SHIFT:		DS	1		;log2 of sectors a cluster
MAXC:		DS	2		;the card's last cluster
T32:		DS	4
U32:		DS	4
EPTR:		DS	2		;the free directory entry
ESEC:		DS	4		;and its sector
COUNT:		DS	2
CLUS:		DS	2
PREV:		DS	2
FIRST:		DS	2		;the chain's first cluster
SCLUS:		DS	2
SVAL:		DS	2
SCOPY:		DS	1
FSEC:		DS	4		;the data sector being filled
LEFT:		DS	2		;sectors still to fill
INCLUS:		DS	1		;sectors left in this cluster

		END	START
