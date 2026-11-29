; con.inc -- the console: characters, lines, names and numbers.

CTRLC		EQU	03H
BS		EQU	08H
LF		EQU	0AH
CR		EQU	0DH
ESC		EQU	1BH
DEL		EQU	7FH

; A out.  Every register kept.
PUTC		EQU	VPUT_CHAR
CRLF		EQU	VPUT_NEW_LINE

; The text that follows the call, up to a 0.
SAY:		EX	(SP),HL
		CALL	VPRINT
		EX	(SP),HL
		RET

; The text at HL, up to a 0.
PUTS		EQU	VPRINT

; A key: wait for one.
GETC:		CALL	VIN_CHAR
		JR	C,GETC
		RET

; Z when the person has typed ^C; a key typed is a pause until the next.
BREAK:		CALL	VIN_CHAR
		JR	C,BREAK1
		CP	CTRLC
		RET	Z
		CALL	GETC
		CP	CTRLC
		RET
BREAK1:		OR	1
		RET

; A line into LINE, ended by CR; ^C empties it.  HL = LINE.
GETLINE:	LD	HL,LINE
		LD	B,0
GETL1:		CALL	GETC
		CP	CR
		JR	Z,GETL4
		CP	CTRLC
		JR	Z,GETL5
		CP	BS
		JR	Z,GETL3
		CP	DEL
		JR	Z,GETL3
		CP	' '
		JR	C,GETL1
		LD	C,A
		LD	A,B
		CP	LINELEN-1
		JR	NC,GETL1
		LD	A,C
		LD	(HL),A
		INC	HL
		INC	B
		CALL	PUTC
		JR	GETL1
GETL3:		LD	A,B
		OR	A
		JR	Z,GETL1
		DEC	HL
		DEC	B
		CALL	SAY
		DB	BS," ",BS,0
		JR	GETL1
GETL5:		CALL	SAY
		DB	"^C",0
		LD	HL,LINE
GETL4:		LD	(HL),0
		CALL	CRLF
		LD	HL,LINE
		RET

; The words of LINE: ARGC of them, their starts in ARGV, each ended by a 0.
SPLIT:		XOR	A
		LD	(ARGC),A
		LD	HL,LINE
		LD	DE,ARGV
SPLIT1:		LD	A,(HL)
		OR	A
		RET	Z
		CP	' '
		JR	NZ,SPLIT2
		INC	HL
		JR	SPLIT1
SPLIT2:		LD	A,(ARGC)
		CP	NARGS
		RET	NC
		INC	A
		LD	(ARGC),A
		EX	DE,HL
		LD	(HL),E
		INC	HL
		LD	(HL),D
		INC	HL
		EX	DE,HL
SPLIT3:		INC	HL
		LD	A,(HL)
		OR	A
		RET	Z
		CP	' '
		JR	NZ,SPLIT3
		LD	(HL),0
		INC	HL
		JR	SPLIT1

; HL = word A of the line (0 the command), or FAIL with the usage.
ARG:		LD	C,A
		LD	A,(ARGC)
		DEC	A
		CP	C
		JR	C,ARG1
		LD	A,C
		ADD	A,A
		LD	L,A
		LD	H,0
		LD	DE,ARGV
		ADD	HL,DE
		LD	A,(HL)
		INC	HL
		LD	H,(HL)
		LD	L,A
		RET
ARG1:		LD	HL,(USAGE)
		JP	FAIL

; Z when the word at HL is the one at DE, both ended by a 0.
SAME:		LD	A,(DE)
		CP	(HL)
		RET	NZ
		OR	A
		RET	Z
		INC	HL
		INC	DE
		JR	SAME

; The word at HL as a card's name: 11 bytes at DE, 8 and 3, upper case,
; padded with spaces.  FAIL when it is not one.
TONAME:		PUSH	DE
		LD	B,11
TONAME1:	LD	A,' '
		LD	(DE),A
		INC	DE
		DJNZ	TONAME1
		POP	DE
		LD	B,8
		LD	A,(HL)
		OR	A
		JR	Z,TONAMEX
		CP	'.'
		JR	Z,TONAMEX
TONAME2:	LD	A,(HL)
		OR	A
		RET	Z
		CP	'.'
		JR	Z,TONAME4
		CALL	NAMECH
		JR	C,TONAMEX
		INC	B
		DEC	B
		JR	Z,TONAMEX	;past 8
		LD	(DE),A
		INC	DE
		DEC	B
		INC	HL
		JR	TONAME2
TONAME4:	INC	HL		;the dot: on to the type
TONAME5:	DEC	B		;the rest of the 8
		INC	B
		JR	Z,TONAME6
		INC	DE
		DEC	B
		JR	TONAME5
TONAME6:	LD	B,3
TONAME7:	LD	A,(HL)
		OR	A
		RET	Z
		CALL	NAMECH
		JR	C,TONAMEX
		INC	B
		DEC	B
		JR	Z,TONAMEX
		LD	(DE),A
		INC	DE
		DEC	B
		INC	HL
		JR	TONAME7
TONAMEX:	LD	HL,MBADNAME
		JP	FAIL

; A as a name's character, upper case; CY when it cannot be one.
NAMECH:		CP	'a'
		JR	C,NAMECH1
		CP	'z'+1
		JR	NC,NAMECH1
		SUB	20H
NAMECH1:	PUSH	HL
		PUSH	BC
		LD	HL,NOTNAME
		LD	B,NOTNAMEL
NAMECH2:	CP	(HL)
		JR	Z,NAMECH3
		INC	HL
		DJNZ	NAMECH2
		POP	BC
		POP	HL
		CP	'!'
		RET	C
		CP	DEL
		CCF
		RET
NAMECH3:	POP	BC
		POP	HL
		SCF
		RET

NOTNAME:	DB	22H,"*+,./:;<=>?[",5CH,"]|"
NOTNAMEL	EQU	$-NOTNAME

; The 11-byte name at HL as NAME.EXT.  A = the characters printed.
PUTNAME:	LD	C,0
		LD	B,8
PUTNAM1:	LD	A,(HL)
		INC	HL
		CP	' '
		JR	Z,PUTNAM2
		CALL	PUTC
		INC	C
PUTNAM2:	DJNZ	PUTNAM1
		LD	A,(HL)
		CP	' '
		JR	Z,PUTNAM4
		LD	A,'.'
		CALL	PUTC
		INC	C
		LD	B,3
PUTNAM3:	LD	A,(HL)
		INC	HL
		CP	' '
		JR	Z,PUTNAM5
		CALL	PUTC
		INC	C
PUTNAM5:	DJNZ	PUTNAM3
PUTNAM4:	LD	A,C
		RET

; B spaces.
SPACES:		LD	A,B
		OR	A
		RET	Z
		LD	A,' '
SPACES1:	CALL	PUTC
		DJNZ	SPACES1
		RET

; The 4-byte number at HL in decimal, right in a field of A characters.
PUTDEC:		LD	(DECW),A
		LD	DE,N32
		CALL	MOV32
		LD	HL,DECBUF+10
		LD	(HL),0
DEC1:		PUSH	HL
		CALL	DIV10		;A = N32 mod 10, N32 = N32 / 10
		POP	HL
		DEC	HL
		ADD	A,'0'
		LD	(HL),A
		PUSH	HL
		LD	HL,N32
		CALL	ZERO32
		POP	HL
		JR	NZ,DEC1
		PUSH	HL
		LD	DE,DECBUF+10
		EX	DE,HL
		OR	A
		SBC	HL,DE		;the digits
		LD	A,(DECW)
		SUB	L
		JR	C,DEC2
		LD	B,A
		CALL	SPACES
DEC2:		POP	HL
		JP	PUTS

; N32 = N32 / 10, A = the remainder.
DIV10:		LD	HL,N32+3
		LD	B,4
		XOR	A
DIV101:		LD	C,(HL)		;A:C over 10, A < 10
		PUSH	BC
		LD	B,8
DIV102:		SLA	C
		RLA
		CP	10
		JR	C,DIV103
		SUB	10
		INC	C
DIV103:		DJNZ	DIV102
		LD	E,C
		POP	BC
		LD	(HL),E
		DEC	HL
		DJNZ	DIV101
		RET

; The word at HL as a decimal number, a K after it for 1024 times: N32.
; NC when it is one.
GETDEC:		PUSH	HL
		LD	DE,0
		LD	(N32),DE
		LD	(N32+2),DE
		LD	A,(HL)
		OR	A
		JR	Z,GETDECN
GETDEC1:	LD	A,(HL)
		OR	A
		JR	Z,GETDECY
		CP	'K'
		JR	Z,GETDECK
		CP	'k'
		JR	Z,GETDECK
		SUB	'0'
		JR	C,GETDECN
		CP	10
		JR	NC,GETDECN
		PUSH	HL
		CALL	MUL10
		POP	HL
		JR	C,GETDECN
		INC	HL
		JR	GETDEC1
GETDECK:	INC	HL
		LD	A,(HL)
		OR	A
		JR	NZ,GETDECN
		LD	B,10
GETDECK1:	LD	HL,N32
		SLA	(HL)
		INC	HL
		RL	(HL)
		INC	HL
		RL	(HL)
		INC	HL
		RL	(HL)
		JR	C,GETDECN
		DJNZ	GETDECK1
GETDECY:	POP	HL
		OR	A
		RET
GETDECN:	POP	HL
		SCF
		RET

; N32 = N32 * 10 + A.  CY past 32 bits.
MUL10:		LD	HL,N32
		LD	B,4
		LD	E,A		;the carry in, a byte at a time
		LD	D,0
MUL101:		PUSH	BC
		LD	A,(HL)
		PUSH	HL
		LD	H,0
		LD	L,A
		ADD	HL,HL		;*2
		LD	B,H
		LD	C,L
		ADD	HL,HL		;*4
		ADD	HL,HL		;*8
		ADD	HL,BC		;*10
		ADD	HL,DE
		LD	E,H
		LD	A,L
		POP	HL
		LD	(HL),A
		INC	HL
		POP	BC
		DJNZ	MUL101
		LD	A,E
		OR	A
		RET	Z
		SCF
		RET
