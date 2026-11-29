; panel -- the front panel's display follows CP/M's disks, and five keys
; pick what it shows.
;
;	panel			put the driver in
;
;	key 1	A01E 0C		drive, track, sector of the last disk call
;	key 2	rd 1234		sectors read
;	key 3	wr 1234		sectors written (the display's w is a u)
;	key 8	0123 45		hours, minutes, seconds since panel was run
;	key C	c001A2B		the SD card sector in the ROM's buffer
;
; Lamp x2 lights on a read, x3 on a write, x4 while a changed sector
; waits to be written to the card.  Every other key is the ROM's, as
; before; a view of the ROM's (0, E, 5, 6, 9) stays until one of these
; five keys is pressed.
;
; For the Z80 Membership Card's CP/M 2.2 (ZMC ROM v1.5) with the front
; panel.  The ROM's interrupt goes on scanning the display and the keys
; while CP/M runs; it calls a routine for each key and one to draw the
; display, both through vectors in RAM.  The driver is those two
; routines, a step ahead of the interrupt that puts the key routine back
; after the ROM has taken it, and a note taken at each of the BIOS's disk
; entries.
;
; A reset takes the driver out: the ROM sets its vectors again and the
; loader loads the BIOS again.  Only vectors the ROM sets on every reset
; are used; UiVec, which it sets at power on only, is left alone.

		INCLUDE	zmc.inc

; More of ZMC v1.5's entry table and variables.  The ROM's own routines
; are not where one build of v1.5 to the next has them (the published
; ZMCV15.HEX and a card's own differ by two bytes from 0C91 on), so the
; two the driver goes on to are read from the card's ROM.
VLED_HOME	EQU	00C5H
VLED_PUT_CHAR	EQU	00C8H		;C = the character; A, B, HL lost
VLED_PUT_BYTE	EQU	00CEH		;A as two hex digits
VLED_PUT_HEX	EQU	00D1H		;A's low digit
HW_LIST		EQU	0FF95H		;bit 0: a front panel is fitted
ANBAR_DEF	EQU	0FFB3H		;the lamps a mode leaves lit
LDISPMODE	EQU	0FFBAH		;the display routine an entry returns to
DISPMODE	EQU	0FFBCH		;the display routine
KEY_EVENT	EQU	0FFBEH		;the key routine
IK_TIMER	EQU	0FFC0H		;not 0: a key entry of the ROM's is open
INT_VEC		EQU	0FFCEH		;where an interrupt goes
LED_ANBAR	EQU	0FFE7H		;the lamps
TICS		EQU	0FFF0H		;the ROM's count of timer interrupts

LAMP_READ	EQU	5		;x2
LAMP_WRITE	EQU	4		;x3
LAMP_DIRTY	EQU	3		;x4
LAMPS		EQU	38H

; The one loader this driver has a place in: Z80MC_GO of 10 Dec 2018,
; BIOS at EE00.  F400-F605 is its banner and boot menu, run once at boot;
; the BIOS calls nothing below PRINTI at F606.  The driver goes after
; the banner, which this program and ramdisk know the loader by, so the
; two go in in either order.
WBOOTV		EQU	0EE03H
LOADERID	EQU	0F405H		;after the banner's CR LF
DRVAT		EQU	0F42BH		;past the banner and the boot's JP CPM_BOOTER
DRVEND		EQU	0F606H
FINDAT		EQU	HSHIM		;the ROM is searched from here, above it

; The timer interrupt comes every 1024 microseconds (the ROM's own
; figure), so a second is 15625/16 of them.
SECOND		EQU	15625

HOLD		EQU	8		;draws a read or write lamp stays lit

		ORG	0100H

START:		LD	HL,(0001H)
		LD	DE,WBOOTV
		OR	A
		SBC	HL,DE
		LD	DE,MLOADER
		JP	NZ,FAIL

		LD	A,(HW_LIST)
		RRA
		LD	DE,MNOPANEL
		JP	NC,FAIL

; In already, this build or another: the interrupt goes to the boot
; menu's memory, where the ROM never puts it.
		LD	A,(INT_VEC+1)
		CP	DRVAT / 256
		LD	DE,MALREADY
		JP	Z,SAY
		CP	(DRVEND-1) / 256
		JP	Z,SAY

		LD	HL,LOADERID
		LD	DE,IDTEXT
		LD	B,IDLEN
ID1:		LD	A,(DE)
		CP	(HL)
		JP	NZ,BADLDR
		INC	HL
		INC	DE
		DJNZ	ID1

; The ROM's idle display routine and its key routine, from the table its
; SD boot writes; and, once no key entry is open, that key routine is the
; one running.
		LD	HL,FINDER
		LD	DE,FINDAT
		LD	BC,FINDERLEN
		LDIR
		CALL	F_FIND
		LD	HL,(F_OUT+6)	;LDISPMODE's and DISPMODE's: the same
		LD	A,H
		OR	L
		JP	Z,BADROM
		LD	DE,(F_OUT+8)
		OR	A
		SBC	HL,DE
		JR	NZ,BADROM
ROM1:		LD	A,(IK_TIMER)
		OR	A
		JR	NZ,ROM1
		LD	HL,(KEY_EVENT)
		LD	DE,(F_OUT+10)
		OR	A
		SBC	HL,DE
		JR	NZ,BADROM

		DI
		LD	HL,DRIVER
		LD	DE,DRVAT
		LD	BC,DRIVERLEN
		LDIR
		LD	HL,(F_OUT+6)
		LD	(P_IDISP+1),HL
		LD	HL,(F_OUT+10)
		LD	(P_IMON),HL
		LD	(P_TOMON+1),HL
		LD	HL,(INT_VEC)
		LD	(P_CHAIN+1),HL

; Take over the BIOS's entries, keeping where each went.
		LD	HL,HOOKS
		LD	B,NHOOKS
HOOK1:		PUSH	BC
		LD	E,(HL)		;the entry's operand
		INC	HL
		LD	D,(HL)
		INC	HL
		LD	C,(HL)		;where the driver keeps the routine
		INC	HL
		LD	B,(HL)
		INC	HL
		LD	A,(DE)
		LD	(BC),A
		INC	DE
		INC	BC
		LD	A,(DE)
		LD	(BC),A
		DEC	DE
		LD	A,(HL)		;the driver's routine
		LD	(DE),A
		INC	HL
		INC	DE
		LD	A,(HL)
		LD	(DE),A
		INC	HL
		POP	BC
		DJNZ	HOOK1

		LD	HL,(TICS)
		LD	(P_LAST),HL
		LD	HL,P_DRAW
		LD	(DISPMODE),HL
		LD	(LDISPMODE),HL
		LD	HL,P_KEY
		LD	(KEY_EVENT),HL
		LD	HL,P_INT
		LD	(INT_VEC),HL
		EI
		LD	DE,MIN
SAY:		LD	C,9
		CALL	BDOS
		JP	0

BADROM:		LD	DE,MROM
		JR	FAIL
BADLDR:		LD	DE,MLOADER
FAIL:		PUSH	DE
		LD	DE,MPANEL
		LD	C,9
		CALL	BDOS
		POP	DE
		JR	SAY

; Each BIOS entry taken over: the entry's operand, where the driver keeps
; the BIOS's routine, the driver's routine.
HOOKS:		DW	WBOOTV+22,T_OHOME+1,T_HOME
		DW	WBOOTV+25,T_OSEL+1,T_SELDSK
		DW	WBOOTV+28,T_OTRK+1,T_SETTRK
		DW	WBOOTV+31,T_OSEC+1,T_SETSEC
		DW	WBOOTV+37,T_OREAD+1,T_READ
		DW	WBOOTV+40,T_OWRITE+1,T_WRITE
NHOOKS		EQU	($-HOOKS)/6

MPANEL:		DB	"panel: $"
MIN:		DB	"keys 1 disk, 2 reads, 3 writes, 8 time, C card sector",13,10,"$"
MALREADY:	DB	"panel is in",13,10,"$"
MLOADER:	DB	"this is not the loader of 10 Dec 2018, the one panel knows a place in",13,10,"$"
MNOPANEL:	DB	"no front panel",13,10,"$"
MROM:		DB	"the ROM's display and key routines are not where ZMC v1.5 names them",13,10,"$"
IDTEXT:		DB	"Z80MC CP/M LOADER.  Dec 10, 2018"
IDLEN		EQU	$-IDTEXT

; =====================================================================
; The search, run at FINDAT with the ROM mapped in and interrupts off:
; the table the ROM's SD boot writes at ANBAR_DEF, its run-mode lamps
; and then GET_REG, PUT_REG, CTRL_C_CHK, LDISPMODE, DISPMODE, KEY_EVENT.
; F_OUT gets the twelve bytes after the first five, or stays 0.

FINDER:
		RORG	FINDAT

F_FIND:		DI
		XOR	A
		OUT	(RAMROM),A
		LD	HL,0
		LD	BC,8000H
F_1:		LD	A,(F_PAT)
		CPIR
		JR	NZ,F_9
		PUSH	HL
		PUSH	BC
		LD	DE,F_PAT+1
		LD	B,F_PATLEN-1
F_2:		LD	A,(DE)
		CP	(HL)
		JR	NZ,F_3
		INC	HL
		INC	DE
		DJNZ	F_2
		LD	DE,F_OUT
		LD	BC,12
		LDIR
		POP	BC
		POP	HL
		JR	F_9
F_3:		POP	BC
		POP	HL
		LD	A,B
		OR	C
		JR	NZ,F_1
F_9:		LD	A,1
		OUT	(RAMROM),A
		EI
		RET

F_PAT:		DW	ANBAR_DEF,16
		DB	82H		;the run-mode lamp
F_PATLEN	EQU	$-F_PAT
F_OUT:		DW	0,0,0,0,0,0
		REND
FINDERLEN	EQU	$-FINDER

; =====================================================================
; The driver, run at DRVAT.

DRIVER:
		RORG	DRVAT

; The BIOS's disk entries, each noted on its way through.
T_HOME:		PUSH	HL
		LD	HL,0
		LD	(P_TRK),HL
		POP	HL
T_OHOME:	JP	0

T_SELDSK:	PUSH	AF
		LD	A,C
		LD	(P_DRV),A
		POP	AF
T_OSEL:		JP	0

T_SETTRK:	LD	(P_TRK),BC
T_OTRK:		JP	0

T_SETSEC:	LD	(P_SEC),BC
T_OSEC:		JP	0

T_READ:		PUSH	HL
		LD	HL,(P_RD)
		INC	HL
		LD	(P_RD),HL
		LD	HL,P_RHOLD
		LD	(HL),HOLD
		POP	HL
T_OREAD:	JP	0

T_WRITE:	PUSH	HL
		LD	HL,(P_WR)
		INC	HL
		LD	(P_WR),HL
		LD	HL,P_WHOLD
		LD	(HL),HOLD
		POP	HL
T_OWRITE:	JP	0

; Ahead of every interrupt, on the registers the ROM's routine is about
; to use: AF and HL are free, the stack is the program's.  One interrupt
; in 256 it puts the key routine back if the ROM has put its own there,
; and counts the time gone by.
P_INT:		LD	HL,P_DIV
		DEC	(HL)
		JR	NZ,P_CHAIN
		LD	HL,(P_IMON)
		LD	A,(KEY_EVENT)
		CP	L
		JR	NZ,PI_1
		LD	A,(KEY_EVENT+1)
		CP	H
		JR	NZ,PI_1
		LD	HL,P_KEY
		LD	(KEY_EVENT),HL
PI_1:		PUSH	DE
		LD	HL,(TICS)
		LD	DE,(P_LAST)
		LD	(P_LAST),HL
		OR	A
		SBC	HL,DE		;interrupts since the last count
		ADD	HL,HL
		ADD	HL,HL
		ADD	HL,HL
		ADD	HL,HL
		LD	DE,(P_ACC)
		ADD	HL,DE
PI_2:		LD	DE,SECOND
		OR	A
		SBC	HL,DE
		JR	C,PI_3
		CALL	P_TICK
		JR	PI_2
PI_3:		ADD	HL,DE
		LD	(P_ACC),HL
		POP	DE
P_CHAIN:	JP	0		;the ROM's interrupt routine

; One second more, in decimal digits.
P_TICK:		LD	A,(P_SS)
		ADD	A,1
		DAA
		CP	60H
		JR	C,PK_1
		XOR	A
		LD	(P_SS),A
		LD	A,(P_MM)
		ADD	A,1
		DAA
		CP	60H
		JR	C,PK_2
		XOR	A
		LD	(P_MM),A
		LD	A,(P_HH)
		ADD	A,1
		DAA
		LD	(P_HH),A
		RET
PK_1:		LD	(P_SS),A
		RET
PK_2:		LD	(P_MM),A
		RET

; A key, in A, from the ROM's scan: AF and HL are free.  The five keys
; are ones the ROM's own routine does nothing with, so every key goes on
; to it.
P_KEY:		LD	L,0
		CP	81H
		JR	Z,PY_1
		INC	L
		CP	82H
		JR	Z,PY_1
		INC	L
		CP	83H
		JR	Z,PY_1
		INC	L
		CP	88H
		JR	Z,PY_1
		INC	L
		CP	8CH
		JR	NZ,P_TOMON
PY_1:		PUSH	AF
		LD	A,L
		LD	(P_VIEW),A
		LD	HL,P_DRAW
		LD	(DISPMODE),HL
		LD	(LDISPMODE),HL
		POP	AF
P_TOMON:	JP	0		;the ROM's key routine

; Draw the view, from the ROM's scan with the ROM mapped: AF and HL are
; free.
P_DRAW:		PUSH	BC
		CALL	VLED_HOME
		LD	A,(P_VIEW)
		OR	A
		JR	Z,PD_DISK
		DEC	A
		JR	Z,PD_RD
		DEC	A
		JR	Z,PD_WR
		DEC	A
		JR	Z,PD_TIME

		LD	C,'c'
		CALL	VLED_PUT_CHAR
		LD	A,(SEC_PTR+2)
		CALL	VLED_PUT_BYTE
		LD	A,(SEC_PTR+1)
		CALL	VLED_PUT_BYTE
		LD	A,(SEC_PTR)
		CALL	VLED_PUT_BYTE
		JR	PD_LAMPS

PD_DISK:	LD	A,(P_DRV)
		ADD	A,'A'
		LD	C,A
		CALL	VLED_PUT_CHAR
		LD	A,(P_TRK+1)
		CALL	VLED_PUT_HEX
		LD	A,(P_TRK)
		CALL	VLED_PUT_BYTE
		LD	C,' '
		CALL	VLED_PUT_CHAR
		LD	A,(P_SEC)
		CALL	VLED_PUT_BYTE
		JR	PD_LAMPS

PD_RD:		LD	C,'r'
		CALL	VLED_PUT_CHAR
		LD	C,'d'
		CALL	VLED_PUT_CHAR
		LD	HL,(P_RD)
		JR	PD_COUNT

PD_WR:		LD	C,'w'
		CALL	VLED_PUT_CHAR
		LD	C,'r'
		CALL	VLED_PUT_CHAR
		LD	HL,(P_WR)
PD_COUNT:	PUSH	HL
		LD	C,' '
		CALL	VLED_PUT_CHAR
		POP	HL
		LD	A,H
		CALL	VLED_PUT_BYTE
		LD	A,L
		CALL	VLED_PUT_BYTE
		JR	PD_LAMPS

PD_TIME:	LD	A,(P_HH)
		CALL	VLED_PUT_BYTE
		LD	A,(P_MM)
		CALL	VLED_PUT_BYTE
		LD	C,' '
		CALL	VLED_PUT_CHAR
		LD	A,(P_SS)
		CALL	VLED_PUT_BYTE

PD_LAMPS:	LD	B,0
		LD	HL,P_RHOLD
		LD	A,(HL)
		OR	A
		JR	Z,PL_1
		DEC	(HL)
		SET	LAMP_READ,B
PL_1:		INC	HL
		LD	A,(HL)
		OR	A
		JR	Z,PL_2
		DEC	(HL)
		SET	LAMP_WRITE,B
PL_2:		LD	A,(DIRTY_DATA)
		OR	A
		JR	Z,PL_3
		SET	LAMP_DIRTY,B
PL_3:		LD	HL,LED_ANBAR
		LD	A,(HL)
		AND	0FFH-LAMPS
		OR	B
		LD	(HL),A
		POP	BC
P_IDISP:	JP	0		;where the ROM's display routines leave

P_IMON:		DW	0		;the ROM's key routine
P_VIEW:		DB	0
P_DRV:		DB	0
P_TRK:		DW	0
P_SEC:		DW	0
P_RD:		DW	0
P_WR:		DW	0
P_RHOLD:	DB	0
P_WHOLD:	DB	0		;follows P_RHOLD
P_DIV:		DB	0
P_LAST:		DW	0
P_ACC:		DW	0
P_SS:		DB	0
P_MM:		DB	0
P_HH:		DB	0
P_TOP:
		REND
DRIVERLEN	EQU	$-DRIVER

		IF	P_TOP > DRVEND
		ERROR	the driver does not fit in the loader's boot menu
		ENDIF

		END	START
