; cd -- show or change the SD card image a CP/M drive holds.
;
;	cd			the images on A: to D:
;	cd b:disk-c		B: holds DISK-C.BIN (.BIN when no type is given)
;	cd a:disk-x /f		A: too; a warm boot reads the system from A:
;
; For the Z80 Membership Card's CP/M 2.2 (ZMC ROM v1.5, loader Z80MC_GO).
; The image's size picks its disk parameters from CPMDISKS.TXT, as the
; loader does at boot.

		INCLUDE	zmc.inc

		ORG	0100H

START:		LD	SP,HSTACK
		CALL	INIT
		LD	DE,MNOSYS
		JP	Z,FAIL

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
		LD	DE,MBADDRV
		JP	NC,FAIL
		LD	(DRIVE),A
		OR	A
		JR	NZ,NAME
		LD	DE,MNEEDF
		LD	A,(FCB2+1)
		CP	'/'
		JP	NZ,FAIL
		LD	A,(FCB2+2)
		CP	'F'
		JP	NZ,FAIL

; The name: no wildcards, .BIN when no type.
NAME:		LD	HL,FCB1+1
		CALL	WILD
		LD	DE,MBADNAME
		JP	Z,FAIL
		LD	HL,FCB1+9
		CALL	DEFBIN

; Two drives on one image would each keep their own map of it.
		XOR	A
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
		LD	DE,MINUSE
		JP	FAIL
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
		LD	DE,MNOFILE
		JP	Z,UNDO

		LD	HL,(SDB)
		LD	DE,SB_SIZE
		ADD	HL,DE
		CALL	FINDDPB
		JP	C,UNDO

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
		LD	DE,MTOOBIG
		JP	C,UNDO
		LD	DE,(HDPB+11)	;directory check bytes
		LD	C,0
		CALL	FITS
		LD	DE,MTOOBIG
		JP	C,UNDO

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
		PUSH	HL
		CALL	PUTNAME
		LD	A,' '
		CALL	PUTC
		POP	HL
		LD	DE,SB_SIZE-SB_NAME+1
		ADD	HL,DE
		CALL	PUTK
		JP	CRLF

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

; ---------------------------------------------------------------------
; Refusals, the line at DE.  UNDO puts the drive's block back first.

UNDO:		PUSH	DE
		LD	HL,SAVE
		LD	DE,(SDB)
		LD	BC,SB_LEN
		LDIR
		POP	DE
FAIL:		PUSH	DE
		LD	DE,MCD
		CALL	PUTS
		POP	DE
		CALL	PUTS
		JP	0

MCD:		DB	"cd: $"
MNONE:		DB	"none",13,10,"$"
MTOOBIG:	DB	"this BIOS has no room for a disk that size on that drive",13,10,"$"
MBADDRV:	DB	"drives are A: to D:",13,10,"$"
MNEEDF:		DB	"a warm boot reads the system from A:; add /F to change it",13,10,"$"
MINUSE:		DB	"another drive holds that image",13,10,"$"

		INCLUDE	zmclib.inc

DRIVE:		DS	1
SCAN:		DS	1
SDB:		DS	2		;the drive's file block
DPB:		DS	2		;the drive's parameter block
SAVE:		DS	SB_LEN
TABS:		DS	NDRIVES*4
BASE:		DS	2
BEST:		DS	2

		END	START
