; cd -- show or change the SD card image a CP/M drive holds.
;
;	cd			the images on A: to D:
;	cd b:disk-c		B: holds DISK-C.BIN (.BIN when no type is given)
;	cd a:disk-x /f		A: too; a warm boot reads the system from A:
;
; For the Z80 Membership Card's CP/M 2.2 (ZMC ROM v1.5, loader Z80MC_GO).
; The image's size picks its disk parameters from CPMDISKS.TXT, as the
; loader does at boot.
;
; The ROM sits over 0000-7FFF while one of its routines runs, so what it
; is handed (the stack, a file block, a number) is kept at 8000 and up.

BDOS		EQU	0005H
FCB1		EQU	005CH		;the first argument, as the CCP parsed it
FCB2		EQU	006CH		;the second

; ROM v1.5: its entry table, its variables, the latch bit that maps it.
VASC2BIN	EQU	00AAH		;(DE) = two hex digits at HL; CY when not hex
VSD_OPEN	EQU	00E3H		;open the file block at FCB_PTR; Z when not found
VLINE_INPUT	EQU	00F2H		;HL = the file's next line; NZ at its end
FCB_PTR		EQU	0FF08H
VIEW_FLAGS	EQU	0FF0CH		;0: an open prints nothing
RRSTATE		EQU	0FFD9H		;what the interrupt routine maps back
RAMROM		EQU	0C1H		;0 = ROM, 1 = RAM

; An SD file block: 32 bytes, never across a page.
SB_NAME		EQU	1
SB_SIZE		EQU	28
SB_LEN		EQU	32
NDRIVES		EQU	4

; Above the ROM's window.
HSHIM		EQU	8000H		;the copy of SHIM
HCFG		EQU	8100H		;file block for CPMDISKS.TXT
HX32		EQU	8120H		;a size read from it
HDPB		EQU	8130H		;the parameters read from it
HSTACK		EQU	8400H

		ORG	0100H

START:		LD	SP,HSTACK
		LD	HL,SHIM
		LD	DE,HSHIM
		LD	BC,SHIMLEN
		LDIR

		LD	C,25		;the default drive
		CALL	BDOS
		LD	(CURDRV),A

		LD	C,0		;A:'s header, and with it A:'s file block
		CALL	SELDSK
		LD	A,H
		OR	L
		JP	Z,NOSYS
		LD	(DPH0),HL
		LD	HL,(FCB_PTR)
		LD	(SDB0),HL

		LD	A,(FCB1+1)
		CP	' '
		JP	Z,SHOW

; The drive: the argument's, or the default.
		LD	A,(FCB1)
		OR	A
		JR	NZ,DRIVE1
		LD	A,(CURDRV)
		INC	A
DRIVE1:		DEC	A
		CP	NDRIVES
		JP	NC,BADDRV
		LD	(DRIVE),A
		OR	A
		JR	NZ,NAME
		LD	A,(FCB2+1)
		CP	'/'
		JP	NZ,NEEDF
		LD	A,(FCB2+2)
		CP	'F'
		JP	NZ,NEEDF

; The name: no wildcards, .BIN when no type.
NAME:		LD	HL,FCB1+1
		LD	B,11
NAME1:		LD	A,(HL)
		CP	'?'
		JP	Z,BADNAME
		INC	HL
		DJNZ	NAME1
		LD	A,(FCB1+9)
		CP	' '
		JR	NZ,HELD
		LD	HL,BIN
		LD	DE,FCB1+9
		LD	BC,3
		LDIR

; Two drives on one image would each keep their own map of it.
HELD:		XOR	A
HELD1:		LD	(SCAN),A
		LD	HL,DRIVE
		CP	(HL)
		JR	Z,HELD3
		CALL	BLOCK
		LD	A,(HL)
		OR	A
		JR	Z,HELD3
		INC	HL
		LD	DE,FCB1+1
		LD	B,11
HELD2:		LD	A,(DE)
		CP	(HL)
		JR	NZ,HELD3
		INC	HL
		INC	DE
		DJNZ	HELD2
		JP	INUSE
HELD3:		LD	A,(SCAN)
		INC	A
		CP	NDRIVES
		JR	NZ,HELD1

; The drive's file block, and its parameter block from its header.
		LD	A,(DRIVE)
		CALL	BLOCK
		LD	(SDB),HL
		LD	A,(DRIVE)
		ADD	A,A
		ADD	A,A
		ADD	A,A
		ADD	A,A
		ADD	A,10
		LD	E,A
		LD	D,0
		LD	HL,(DPH0)
		ADD	HL,DE
		LD	E,(HL)
		INC	HL
		LD	D,(HL)
		LD	(DPB),DE

; Open the new image in the drive's block; the old block is kept to put
; back if anything fails.
		LD	HL,(SDB)
		LD	DE,SAVE
		LD	BC,SB_LEN
		LDIR
		LD	HL,FCB1+1
		LD	DE,(SDB)
		INC	DE
		LD	BC,11
		LDIR
		LD	HL,(SDB)
		CALL	OPEN
		JP	Z,NOFILE

; Find the line of CPMDISKS.TXT for a file of this size.
		XOR	A
		LD	(HCFG),A
		LD	HL,CFGNAME
		LD	DE,HCFG+SB_NAME
		LD	BC,11
		LDIR
		LD	HL,HCFG
		CALL	OPEN
		JP	Z,NOCFG

LINE:		LD	IY,VLINE_INPUT
		CALL	HSHIM
		JP	NZ,NOSIZE
		LD	DE,HX32
		LD	B,4
LINE1:		PUSH	BC
		LD	IY,VASC2BIN
		CALL	HSHIM
		POP	BC
		JR	C,LINE		;not a size line
		INC	DE
		DJNZ	LINE1

		PUSH	HL
		LD	HL,(SDB)
		LD	DE,SB_SIZE
		ADD	HL,DE
		LD	DE,HX32
		LD	B,4
LINE2:		LD	A,(DE)
		CP	(HL)
		JR	NZ,LINE3
		INC	HL
		INC	DE
		DJNZ	LINE2
LINE3:		POP	HL
		JR	NZ,LINE

		INC	HL		;the space after the size
		LD	DE,HDPB
		LD	B,15
LINE4:		PUSH	BC
		LD	IY,VASC2BIN
		CALL	HSHIM
		POP	BC
		JP	C,BADCFG
		INC	DE
		DJNZ	LINE4

; The BIOS keeps an allocation vector and a directory check vector for
; each drive; the new disk's must fit the room it gave them.
		CALL	TABLES
		LD	HL,(HDPB+5)	;blocks - 1; a bit a block
		SRL	H
		RR	L
		SRL	H
		RR	L
		SRL	H
		RR	L
		INC	HL
		EX	DE,HL
		LD	C,2
		CALL	FITS
		JP	C,TOOBIG
		LD	DE,(HDPB+11)	;directory check bytes
		LD	C,0
		CALL	FITS
		JP	C,TOOBIG

		LD	HL,HDPB
		LD	DE,(DPB)
		LD	BC,15
		LDIR

		LD	A,(DRIVE)
		CALL	ROW
		JP	0		;the warm boot logs every drive in again

; ---------------------------------------------------------------------
; The images on every drive.

SHOW:		XOR	A
SHOW1:		PUSH	AF
		CALL	ROW
		POP	AF
		INC	A
		CP	NDRIVES
		JR	NZ,SHOW1
		JP	0

; A = drive.  "B: DISK-B.BIN 250K"
ROW:		PUSH	AF
		ADD	A,'A'
		CALL	PUTC
		LD	A,':'
		CALL	PUTC
		LD	A,' '
		CALL	PUTC
		POP	AF
		CALL	BLOCK
		LD	A,(HL)
		OR	A
		JR	NZ,ROW1
		LD	DE,MNONE
		JP	PUTS
ROW1:		INC	HL
		LD	B,8
		CALL	PUTN
		LD	A,'.'
		CALL	PUTC
		LD	B,3
		CALL	PUTN
		LD	A,' '
		CALL	PUTC
		LD	DE,SB_SIZE-SB_NAME-11+1
		ADD	HL,DE		;the size's second byte
		LD	E,(HL)
		INC	HL
		LD	D,(HL)
		INC	HL
		LD	A,(HL)
		SRL	A		;bytes / 1024
		RR	D
		RR	E
		SRL	A
		RR	D
		RR	E
		EX	DE,HL
		CALL	PUTDEC
		LD	DE,MK
		JP	PUTS

; B characters at HL, the blanks left out.
PUTN:		LD	A,(HL)
		INC	HL
		CP	' '
		CALL	NZ,PUTC
		DJNZ	PUTN
		RET

; HL in decimal.
PUTDEC:		LD	B,0		;no digit yet
		LD	DE,-10000
		CALL	DIGIT
		LD	DE,-1000
		CALL	DIGIT
		LD	DE,-100
		CALL	DIGIT
		LD	DE,-10
		CALL	DIGIT
		LD	A,L
		ADD	A,'0'
		JP	PUTC
DIGIT:		LD	A,'0'-1
DIGIT1:		INC	A
		ADD	HL,DE
		JR	C,DIGIT1
		SBC	HL,DE
		CP	'0'
		JR	NZ,DIGIT2
		INC	B
		DEC	B
		RET	Z
DIGIT2:		LD	B,1
		JP	PUTC

PUTC:		PUSH	HL
		PUSH	DE
		PUSH	BC
		LD	E,A
		LD	C,2
		CALL	BDOS
		POP	BC
		POP	DE
		POP	HL
		RET

PUTS:		LD	C,9
		JP	BDOS

; ---------------------------------------------------------------------

; TABS = each header's check vector and allocation vector addresses.
TABLES:		LD	HL,(DPH0)
		LD	DE,12
		ADD	HL,DE
		LD	DE,TABS
		LD	B,NDRIVES
TABLES1:	PUSH	BC
		LD	BC,4
		LDIR
		LD	BC,12
		ADD	HL,BC
		POP	BC
		DJNZ	TABLES1
		RET

; CY when DE bytes do not fit the drive's table C (0 check, 2 allocation).
; A table's room runs to the next table above it; the topmost has none
; above, and goes by the same table of another drive.
FITS:		PUSH	DE
		LD	A,(DRIVE)
		CALL	ROOM
		JR	NZ,FITS2
		LD	A,(DRIVE)
		OR	A
		LD	A,0
		JR	NZ,FITS1
		INC	A
FITS1:		CALL	ROOM
FITS2:		POP	DE
		OR	A
		SBC	HL,DE
		RET

; HL = the room of drive A's table C.  Z when no table lies above it.
ROOM:		ADD	A,A
		ADD	A,A
		ADD	A,C
		LD	E,A
		LD	D,0
		LD	HL,TABS
		ADD	HL,DE
		LD	E,(HL)
		INC	HL
		LD	D,(HL)
		LD	(BASE),DE
		LD	HL,0FFFFH
		LD	(BEST),HL
		LD	IX,TABS
		LD	B,NDRIVES*2
ROOM1:		LD	L,(IX+0)
		LD	H,(IX+1)
		LD	DE,(BASE)
		OR	A
		SBC	HL,DE
		JR	C,ROOM2		;below it
		JR	Z,ROOM2		;itself
		EX	DE,HL
		LD	HL,(BEST)
		OR	A
		SBC	HL,DE
		JR	C,ROOM2		;farther than the best
		LD	(BEST),DE
ROOM2:		INC	IX
		INC	IX
		DJNZ	ROOM1
		LD	HL,(BEST)
		LD	A,H
		AND	L
		INC	A
		RET

; HL = drive A's file block.
BLOCK:		RRCA			;* 32
		RRCA
		RRCA
		LD	E,A
		LD	D,0
		LD	HL,(SDB0)
		ADD	HL,DE
		RET

; Open the file block at HL.  Z when the card has no such file.
OPEN:		LD	(FCB_PTR),HL
		XOR	A
		LD	(VIEW_FLAGS),A
		LD	IY,VSD_OPEN
		JP	HSHIM

; The BIOS's SELDSK, three entries past the warm boot's.
SELDSK:		LD	HL,(0001H)
		LD	DE,24
		ADD	HL,DE
		JP	(HL)

; Call the ROM routine at IY.  Runs from its copy at HSHIM.
SHIM:		PUSH	AF
		XOR	A
		LD	(RRSTATE),A
		OUT	(RAMROM),A
		POP	AF
		CALL	HSHIM+(SHIMJP-SHIM)
		PUSH	AF
		LD	A,1
		LD	(RRSTATE),A
		OUT	(RAMROM),A
		POP	AF
		RET
SHIMJP:		JP	(IY)
SHIMLEN		EQU	$-SHIM

; ---------------------------------------------------------------------
; Refusals.  After the drive's block was changed, it is put back first.

NOFILE:		LD	DE,MNOFILE
		JR	UNDO
NOCFG:		LD	DE,MNOCFG
		JR	UNDO
NOSIZE:		LD	DE,MNOSIZE
		JR	UNDO
TOOBIG:		LD	DE,MTOOBIG
		JR	UNDO
BADCFG:		LD	DE,MBADCFG
UNDO:		PUSH	DE
		LD	HL,SAVE
		LD	DE,(SDB)
		LD	BC,SB_LEN
		LDIR
		POP	DE
		JR	FAIL

NOSYS:		LD	DE,MNOSYS
		JR	FAIL
BADDRV:		LD	DE,MBADDRV
		JR	FAIL
NEEDF:		LD	DE,MNEEDF
		JR	FAIL
BADNAME:	LD	DE,MBADNAME
		JR	FAIL
INUSE:		LD	DE,MINUSE
FAIL:		CALL	PUTS
		JP	0

MNONE:		DB	"none",13,10,"$"
MK:		DB	"K",13,10,"$"
MNOFILE:	DB	"cd: no such image on the SD card",13,10,"$"
MNOCFG:		DB	"cd: no CPMDISKS.TXT on the SD card",13,10,"$"
MNOSIZE:	DB	"cd: CPMDISKS.TXT lists no disk of that size",13,10,"$"
MBADCFG:	DB	"cd: bad parameters in CPMDISKS.TXT",13,10,"$"
MTOOBIG:	DB	"cd: this BIOS has no room for a disk that size on that drive",13,10,"$"
MNOSYS:		DB	"cd: drive A: is not an SD card image",13,10,"$"
MBADDRV:	DB	"cd: drives are A: to D:",13,10,"$"
MNEEDF:		DB	"cd: a warm boot reads the system from A:; add /F to change it",13,10,"$"
MBADNAME:	DB	"cd: one image, no wildcards",13,10,"$"
MINUSE:		DB	"cd: another drive holds that image",13,10,"$"

BIN:		DB	"BIN"
CFGNAME:	DB	"CPMDISKSTXT"

CURDRV:		DS	1
DRIVE:		DS	1
SCAN:		DS	1
DPH0:		DS	2		;A:'s header
SDB0:		DS	2		;A:'s file block
SDB:		DS	2		;the drive's file block
DPB:		DS	2		;the drive's parameter block
SAVE:		DS	SB_LEN
TABS:		DS	NDRIVES*4
BASE:		DS	2
BEST:		DS	2

		END	START
