; vi.inc -- a file on the card edited on the screen, in vi's way, on a
; VT100 of 24 rows of 80.
;
;	vi FILE
;
; The whole file is held in RAM, its lines ended by LF; a file whose
; lines end CR LF is written back so.  A line longer than the screen is
; cut at its edge, a tab is to the next column of 8.
;
; Moving:	h j k l, the arrows, 0 ^ $, w b, G (nG to line n), ^F ^B
; Changing:	i a I A o O, then text, ESC; x X r, dd D J, yy p P
; Finding:	/text, n
; Ending:	:w :q :wq :x :q!, ZZ; :n to line n; ^L draws it again
;
; A count before x, dd, yy, j, k, p, P does it that many times.

VROWS		EQU	23		;the text's; the 24th is the status line
VCOLS		EQU	79		;one short, so no terminal wraps
YMAX		EQU	2048		;what yy and dd keep

DO_VI:		LD	A,1
		CALL	ARGNAME
		LD	HL,NAME
		LD	DE,RNAME
		LD	BC,11
		LDIR
		XOR	A
		LD	(VDOS),A
		LD	(VMOD),A
		LD	HL,0
		LD	(YLEN),HL
		LD	(VMSG),HL
		LD	(SPAT),A
		LD	HL,TBUF
		LD	(TEND),HL
		CALL	ROPEN
		LD	HL,MVNEW
		JP	Z,VI4
		LD	HL,(RSIZE+2)
		LD	A,H
		OR	L
		JR	NZ,VI1
		LD	HL,(RSIZE)
		LD	DE,TLIM-TBUF
		OR	A
		SBC	HL,DE
		JR	C,VI2
VI1:		LD	HL,MVBIG
		JP	FAIL
VI2:		LD	HL,0
		LD	(RSEC),HL
		LD	DE,TBUF
VI3:		LD	HL,RSIZE
		CALL	ZERO32
		JR	Z,VI5
		PUSH	DE
		LD	HL,(RSEC)
		CALL	RSECT
		LD	HL,(RSEC)
		INC	HL
		LD	(RSEC),HL
		LD	BC,512
		LD	HL,(RSIZE)
		LD	A,(RSIZE+2)
		OR	A
		JR	NZ,VI31
		OR	A
		SBC	HL,BC
		JR	NC,VI31
		LD	BC,(RSIZE)
VI31:		LD	D,B
		LD	E,C
		LD	HL,RSIZE
		CALL	SUBDE32
		POP	DE
		LD	HL,SD_RAM_BUFFER
		LDIR
		JR	VI3
; CR LF to LF.
VI5:		LD	(TEND),DE
		LD	HL,TBUF
		LD	DE,TBUF
VI6:		CALL	ATEND
		JR	NC,VI8
		LD	A,(HL)
		INC	HL
		CP	CR
		JR	NZ,VI7
		CALL	ATEND
		LD	A,CR
		JR	NC,VI7
		LD	A,(HL)
		CP	LF
		LD	A,CR
		JR	NZ,VI7
		LD	(VDOS),A
		JR	VI6
VI7:		LD	(DE),A
		INC	DE
		JR	VI6
VI8:		LD	(TEND),DE
		LD	HL,MVREAD
VI4:		LD	(VMSG),HL

		LD	HL,TBUF
		LD	(TOP),HL
		LD	(CUR),HL
		LD	(FAILSP),SP
		LD	HL,VFAILED
		LD	(FAILTO),HL
		CALL	SAY
		DB	ESC,"[2J",0
		LD	A,1
		LD	(VFULL),A

; ---------------------------------------------------------------------
; The loop: the screen brought up to date, then a key.

VLOOP:		CALL	VSHOW
		XOR	A
		LD	(VNUM),A
		LD	HL,0
		LD	(VCOUNT),HL
VLOOP1:		CALL	VKEY
		CP	'1'
		JR	C,VLOOP2
		CP	'9'+1
		JR	C,VDIGIT
		JR	VLOOP3
VLOOP2:		CP	'0'
		JR	NZ,VLOOP3
		LD	C,A
		LD	A,(VNUM)
		OR	A
		LD	A,C
		JR	Z,VLOOP3	;0 alone is the line's start
VDIGIT:		SUB	'0'
		LD	HL,(VCOUNT)
		ADD	HL,HL
		LD	D,H
		LD	E,L
		ADD	HL,HL
		ADD	HL,HL
		ADD	HL,DE
		LD	E,A
		LD	D,0
		ADD	HL,DE
		LD	(VCOUNT),HL
		LD	A,1
		LD	(VNUM),A
		JR	VLOOP1
VLOOP3:		CP	80H		;an arrow is its letter
		JR	C,VLOOP31
		AND	7FH
VLOOP31:	LD	HL,VKEYS
VLOOP4:		LD	C,(HL)
		INC	HL
		LD	E,(HL)
		INC	HL
		LD	D,(HL)
		INC	HL
		INC	C
		DEC	C
		JR	Z,VLOOP5	;not a command
		CP	C
		JR	NZ,VLOOP4
		LD	HL,VLOOP
		PUSH	HL
		EX	DE,HL
		JP	(HL)
VLOOP5:		JR	VLOOP

; The count, 1 when none was typed.  HL, and BC as well.
VTIMES:		LD	HL,(VCOUNT)
		LD	A,H
		OR	L
		JR	NZ,VTIMES1
		INC	HL
VTIMES1:	LD	B,H
		LD	C,L
		RET

VKEYS:		DB	'h'
		DW	VLEFT
		DB	BS
		DW	VLEFT
		DB	'l'
		DW	VRIGHT
		DB	' '
		DW	VRIGHT
		DB	'j'
		DW	VDOWN
		DB	0EH		;^N
		DW	VDOWN
		DB	'k'
		DW	VUP
		DB	10H		;^P
		DW	VUP
		DB	'0'
		DW	VBOL
		DB	'^'
		DW	VFIRST
		DB	'$'
		DW	VEOL
		DB	'w'
		DW	VWORD
		DB	'b'
		DW	VBACK
		DB	'G'
		DW	VGOTO
		DB	06H		;^F
		DW	VPGDN
		DB	02H		;^B
		DW	VPGUP
		DB	0CH		;^L
		DW	VREDRAW
		DB	07H		;^G
		DW	VWHERE
		DB	'x'
		DW	VDELX
		DB	'X'
		DW	VDELBX
		DB	'r'
		DW	VREPL
		DB	'd'
		DW	VDD
		DB	'D'
		DW	VDEOL
		DB	'J'
		DW	VJOIN
		DB	'y'
		DW	VYY
		DB	'p'
		DW	VPUTA
		DB	'P'
		DW	VPUTB
		DB	'i'
		DW	VINS
		DB	'a'
		DW	VAPP
		DB	'I'
		DW	VINSB
		DB	'A'
		DW	VAPPE
		DB	'o'
		DW	VOPEN
		DB	'O'
		DW	VOPENB
		DB	'/'
		DW	VFIND
		DB	'n'
		DW	VNEXT
		DB	':'
		DW	VEX
		DB	'Z'
		DW	VZZ
		DB	ESC
		DW	VARROW
		DB	0

; ---------------------------------------------------------------------
; Keys.  An arrow is ESC [ and a letter, and comes as 80H and h j k or
; l; ESC alone is ESC.  A key typed straight after an ESC is kept for the
; next call.

VKEY:		LD	A,(VPEND)
		OR	A
		JR	Z,VKEY0
		PUSH	AF
		XOR	A
		LD	(VPEND),A
		POP	AF
		RET
VKEY0:		CALL	GETC
		CP	ESC
		RET	NZ
		LD	A,1
		CALL	VTIMED_GETCHAR
		JR	C,VKEY2
		CP	'['
		JR	Z,VKEY3
		LD	(VPEND),A
		JR	VKEY2
VKEY3:		LD	A,XTO_CHAR
		CALL	VTIMED_GETCHAR
		JR	C,VKEY2
		CP	'A'
		LD	C,'k'
		JR	Z,VKEY1
		CP	'B'
		LD	C,'j'
		JR	Z,VKEY1
		CP	'C'
		LD	C,'l'
		JR	Z,VKEY1
		CP	'D'
		LD	C,'h'
		JR	NZ,VKEY2
VKEY1:		LD	A,80H		;an arrow: 80H and its key
		OR	C
		RET
VKEY2:		LD	A,ESC
		RET

; In the command loop an arrow is its letter.
VARROW:		RET

; ---------------------------------------------------------------------
; Lines.  A line's start is the text's start or a byte after an LF; its
; end is its LF, or the text's end.  The end of a text whose last byte is
; an LF starts no line.

; NC when HL is at the text's end.
ATEND:		PUSH	DE
		LD	DE,(TEND)
		OR	A
		SBC	HL,DE
		ADD	HL,DE
		POP	DE
		RET

; HL = the start of HL's line.
LSTART:		PUSH	DE
		LD	DE,TBUF
LSTART1:	OR	A
		SBC	HL,DE
		ADD	HL,DE
		JR	Z,LSTART2
		DEC	HL
		LD	A,(HL)
		CP	LF
		JR	NZ,LSTART1
		INC	HL
LSTART2:	POP	DE
		RET

; HL = the end of HL's line.
LEND:		CALL	ATEND
		RET	NC
		LD	A,(HL)
		CP	LF
		RET	Z
		INC	HL
		JR	LEND

; HL = the start of the next line; CY when there is none.
NEXTL:		CALL	LEND
		CALL	ATEND
		CCF
		RET	C
		INC	HL
		CALL	ATEND
		CCF
		RET

; HL, a line's start, to the line before's; CY when it is the first.
PREVL:		PUSH	DE
		LD	DE,TBUF
		OR	A
		SBC	HL,DE
		ADD	HL,DE
		POP	DE
		SCF
		RET	Z
		DEC	HL
		CALL	LSTART
		OR	A
		RET

; A = the screen column of HL in its line.  HL kept.
COLOF:		PUSH	HL
		PUSH	DE
		EX	DE,HL
		LD	H,D
		LD	L,E
		CALL	LSTART
		LD	C,0
COLOF1:		OR	A
		SBC	HL,DE
		ADD	HL,DE
		JR	Z,COLOF3
		LD	A,(HL)
		INC	HL
		CALL	COLNEXT
		JR	COLOF1
COLOF3:		LD	A,C
		POP	DE
		POP	HL
		RET

; C, the column before character A, to the one after it.
COLNEXT:	CP	09H
		JR	Z,COLNEXT1
		INC	C
		RET	NZ
		DEC	C		;no further than 255
		RET
COLNEXT1:	LD	A,C
		OR	7
		INC	A
		RET	Z
		LD	C,A
		RET

; HL, a line's start, to the character at column A or the last before it;
; on a line's LF only when the line is empty.
ATCOL:		LD	B,A
		LD	C,0
ATCOL1:		CALL	ATEND
		JR	NC,ATCOL3
		LD	A,(HL)
		CP	LF
		JR	Z,ATCOL3
		CALL	COLNEXT
		LD	A,C
		DEC	A
		CP	B
		RET	NC		;this character covers the column
		INC	HL
		JR	ATCOL1
ATCOL3:		JR	VFIXAT

; In the command loop the cursor is on a character: not past the line's
; last, unless the line is empty.
VFIX:		LD	HL,(CUR)
		CALL	VLAST
		CALL	VFIXAT
		LD	(CUR),HL
		RET

; HL, if it is past a last LF, to the last line's start.
VLAST:		CALL	ATEND
		RET	C
		LD	DE,TBUF
		OR	A
		SBC	HL,DE
		ADD	HL,DE
		RET	Z
		DEC	HL
		LD	A,(HL)
		INC	HL
		CP	LF
		RET	NZ
		DEC	HL
		JP	LSTART
VFIXAT:		PUSH	HL
		CALL	LSTART
		EX	DE,HL
		POP	HL
		PUSH	HL
		CALL	ATEND
		JR	NC,VFIX1
		LD	A,(HL)
		CP	LF
		JR	NZ,VFIX2
VFIX1:		OR	A		;at the end: back one, if not the start
		SBC	HL,DE
		POP	HL
		RET	Z
		DEC	HL
		RET
VFIX2:		POP	HL
		RET

; ---------------------------------------------------------------------
; The screen.

; ESC [ row ; col H, both from 0 in B and C.
GOTO:		CALL	SAY
		DB	ESC,"[",0
		LD	A,B
		INC	A
		CALL	PUTN
		LD	A,';'
		CALL	PUTC
		LD	A,C
		INC	A
		CALL	PUTN
		LD	A,'H'
		JP	PUTC

; A in decimal; BC kept.
PUTN:		PUSH	BC
		CALL	PUTN0
		POP	BC
		RET
PUTN0:		LD	C,'0'-1
		CP	100
		JR	C,PUTN2
PUTN1:		INC	C
		SUB	100
		JR	NC,PUTN1
		ADD	A,100
		PUSH	AF
		LD	A,C
		CALL	PUTC
		POP	AF
		LD	C,'0'-1
		JR	PUTN3
PUTN2:		CP	10
		JR	C,PUTN4
PUTN3:		INC	C
		SUB	10
		JR	NC,PUTN3
		ADD	A,10
		PUSH	AF
		LD	A,C
		CALL	PUTC
		POP	AF
PUTN4:		ADD	A,'0'
		JP	PUTC

; The line at HL on the screen, from where the cursor is, to its edge;
; HL = the next line's start, CY when there is none.
VLINE:		LD	C,0
VLINE1:		CALL	ATEND
		JR	NC,VLINE5
		LD	A,(HL)
		INC	HL
		CP	LF
		JR	Z,VLINE4
		CP	09H
		JR	Z,VLINE3
		LD	B,A
		LD	A,C
		CP	VCOLS
		JR	NC,VLINE1	;past the edge: not shown
		LD	A,B
		CP	' '
		JR	C,VLINE2
		CP	DEL
		JR	C,VLINE21
VLINE2:		LD	A,'?'
VLINE21:	CALL	PUTC
		INC	C
		JR	VLINE1
VLINE3:		LD	A,C
		CP	VCOLS
		JR	NC,VLINE1
		LD	A,' '
		CALL	PUTC
		INC	C
		LD	A,C
		AND	7
		JR	NZ,VLINE3
		JR	VLINE1
VLINE4:		CALL	VEEOL
		OR	A
		RET
VLINE5:		CALL	VEEOL
		SCF
		RET

VEEOL:		CALL	SAY
		DB	ESC,"[K",0
		RET

; Rows B to the last, from the line at HL.
VROWSFROM:	PUSH	BC
		LD	C,0
		CALL	GOTO
		POP	BC
		CALL	ATEND
		JR	NC,VROWS3
VROWS1:		PUSH	BC
		CALL	VLINE
		POP	BC
		INC	B
		JR	C,VROWS3
		CALL	ATEND
		JR	NC,VROWS3	;the text ended with its LF
		LD	A,B
		CP	VROWS
		RET	NC
		PUSH	BC
		PUSH	HL
		LD	C,0
		CALL	GOTO
		POP	HL
		POP	BC
		JR	VROWS1
; Past the text: a ~ a row.
VROWS3:		LD	A,B
		CP	VROWS
		RET	NC
		PUSH	BC
		LD	C,0
		CALL	GOTO
		CALL	SAY
		DB	"~",ESC,"[K",0
		POP	BC
		INC	B
		JR	VROWS3

; B = the cursor's row, from TOP; CY when it is past the screen.
VROW:		LD	HL,(CUR)
		CALL	LSTART
		EX	DE,HL
		LD	HL,(TOP)
		LD	B,0
VROW1:		OR	A
		SBC	HL,DE
		ADD	HL,DE
		RET	Z
		PUSH	DE
		CALL	NEXTL
		POP	DE
		JR	C,VROW2
		INC	B
		LD	A,B
		CP	VROWS
		JR	C,VROW1
VROW2:		SCF
		RET

; Bring the screen up to date and put the cursor on it.
VSHOW:		CALL	VFIX
		LD	HL,(CUR)	;before the top: the top is its line
		LD	DE,(TOP)
		OR	A
		SBC	HL,DE
		JR	NC,VSHOW1
		LD	HL,(CUR)
		CALL	LSTART
		LD	(TOP),HL
		LD	A,1
		LD	(VFULL),A
VSHOW1:		CALL	VROW
		JR	NC,VSHOW3
; Past the bottom: the top half a screen back from the cursor's line.
		LD	HL,(CUR)
		CALL	LSTART
		LD	B,VROWS/2
VSHOW2:		PUSH	BC
		CALL	PREVL
		POP	BC
		JR	C,VSHOW21
		DJNZ	VSHOW2
		JR	VSHOW22
VSHOW21:	LD	HL,TBUF
VSHOW22:	LD	(TOP),HL
		LD	A,1
		LD	(VFULL),A
		CALL	VROW
VSHOW3:		LD	A,(VFULL)
		OR	A
		JR	Z,VSHOW4
		PUSH	BC
		LD	B,0
		LD	HL,(TOP)
		CALL	VROWSFROM
		POP	BC
		JR	VSHOW6
VSHOW4:		LD	A,(VREST)
		OR	A
		JR	Z,VSHOW5
		PUSH	BC
		LD	HL,(CUR)
		CALL	LSTART
		CALL	VROWSFROM
		POP	BC
		JR	VSHOW6
VSHOW5:		LD	A,(VONE)
		OR	A
		JR	Z,VSHOW6
		PUSH	BC
		LD	C,0
		CALL	GOTO
		LD	HL,(CUR)
		CALL	LSTART
		CALL	VLINE
		POP	BC
VSHOW6:		XOR	A
		LD	(VFULL),A
		LD	(VREST),A
		LD	(VONE),A
; The status line: what was said, once.
		PUSH	BC
		LD	B,VROWS
		LD	C,0
		CALL	GOTO
		LD	HL,(VMSG)
		LD	A,H
		OR	L
		JR	Z,VSHOW7
		CALL	PUTS
		LD	HL,0
		LD	(VMSG),HL
		LD	A,1
		LD	(VSAID),A
		JR	VSHOW8
VSHOW7:		LD	A,(VSAID)
		OR	A
		JR	Z,VSHOW9
		XOR	A
		LD	(VSAID),A
VSHOW8:		CALL	VEEOL
VSHOW9:		POP	BC
		LD	HL,(CUR)
		CALL	COLOF
		CP	VCOLS
		JR	C,VSHOW10
		LD	A,VCOLS-1
VSHOW10:	LD	C,A
		JP	GOTO

; ---------------------------------------------------------------------
; Moving.

VLEFT:		CALL	VTIMES
VLEFT1:		LD	HL,(CUR)
		PUSH	HL
		CALL	LSTART
		EX	DE,HL
		POP	HL
		OR	A
		SBC	HL,DE
		RET	Z
		ADD	HL,DE
		DEC	HL
		LD	(CUR),HL
		DEC	BC
		LD	A,B
		OR	C
		JR	NZ,VLEFT1
		RET

VRIGHT:		CALL	VTIMES
VRIGHT1:	LD	HL,(CUR)
		CALL	ATEND
		RET	NC
		LD	A,(HL)
		CP	LF
		RET	Z
		INC	HL
		CALL	ATEND
		RET	NC
		LD	A,(HL)
		CP	LF
		RET	Z		;the last character: stay on it
		LD	(CUR),HL
		DEC	BC
		LD	A,B
		OR	C
		JR	NZ,VRIGHT1
		RET

VDOWN:		CALL	VTIMES
VDOWN1:		PUSH	BC
		LD	HL,(CUR)
		CALL	COLOF
		PUSH	AF
		CALL	NEXTL
		POP	BC
		JR	C,VDOWN2
		LD	A,B
		CALL	ATCOL
		LD	(CUR),HL
		POP	BC
		DEC	BC
		LD	A,B
		OR	C
		JR	NZ,VDOWN1
		RET
VDOWN2:		POP	BC
		RET

VUP:		CALL	VTIMES
VUP1:		PUSH	BC
		LD	HL,(CUR)
		CALL	COLOF
		PUSH	AF
		CALL	LSTART
		CALL	PREVL
		POP	BC
		JR	C,VDOWN2
		LD	A,B
		CALL	ATCOL
		LD	(CUR),HL
		POP	BC
		DEC	BC
		LD	A,B
		OR	C
		JR	NZ,VUP1
		RET

VBOL:		LD	HL,(CUR)
		CALL	LSTART
		LD	(CUR),HL
		RET

VFIRST:		CALL	VBOL
VFIRST1:	CALL	ATEND
		RET	NC
		LD	A,(HL)
		CP	' '
		JR	Z,VFIRST2
		CP	09H
		RET	NZ
VFIRST2:	INC	HL
		LD	(CUR),HL
		JR	VFIRST1

VEOL:		LD	HL,(CUR)
		CALL	LEND
		LD	(CUR),HL
		RET			;VFIX puts it on the last character

; w: to the next word's start: past this word, then past spaces.
VWORD:		LD	HL,(CUR)
		CALL	ATEND
		RET	NC
		LD	A,(HL)
		CALL	WORDCH
		LD	B,A
VWORD1:		CALL	ATEND
		JR	NC,VWORD3
		LD	A,(HL)
		CALL	WORDCH
		CP	B
		JR	NZ,VWORD2
		OR	A
		JR	Z,VWORD2	;spaces end at the first not
		INC	HL
		JR	VWORD1
VWORD2:		CALL	ATEND
		JR	NC,VWORD3
		LD	A,(HL)
		CALL	WORDCH
		OR	A
		JR	NZ,VWORD3
		LD	A,(HL)
		CP	LF
		JR	Z,VWORD21
		INC	HL
		JR	VWORD2
VWORD21:	INC	HL		;over the line's end, onto the next
		CALL	ATEND
		JR	NC,VWORD3
		LD	A,(HL)
		CP	LF
		JR	NZ,VWORD2
VWORD3:		LD	(CUR),HL
		RET

; b: back to this word's start, or the last one's.
VBACK:		LD	HL,(CUR)
VBACK1:		LD	DE,TBUF
		OR	A
		SBC	HL,DE
		ADD	HL,DE
		JR	Z,VWORD3
		DEC	HL
		LD	A,(HL)
		CALL	WORDCH
		OR	A
		JR	Z,VBACK1	;spaces back to a word
		LD	B,A
VBACK2:		LD	DE,TBUF
		OR	A
		SBC	HL,DE
		ADD	HL,DE
		JR	Z,VWORD3
		DEC	HL
		LD	A,(HL)
		CALL	WORDCH
		CP	B
		JR	Z,VBACK2
		INC	HL
		JR	VWORD3

; A's kind: 0 a space or a line's end, 1 a letter, digit or _, 2 other.
WORDCH:		CP	' '+1
		JR	NC,WORDCH1
		XOR	A
		RET
WORDCH1:	CP	'_'
		JR	Z,WORDCH2
		CP	'0'
		JR	C,WORDCH3
		CP	'9'+1
		JR	C,WORDCH2
		AND	0DFH
		CP	'A'
		JR	C,WORDCH3
		CP	'Z'+1
		JR	NC,WORDCH3
WORDCH2:	LD	A,1
		RET
WORDCH3:	LD	A,2
		RET

; G: line n, or the last.
VGOTO:		LD	HL,(VCOUNT)
		LD	A,H
		OR	L
		JR	NZ,VGOLINE
		LD	HL,(TEND)
		CALL	VLAST
		CALL	LSTART
		LD	(CUR),HL
		RET
; To line HL, the last when there are fewer.
VGOLINE:	LD	B,H
		LD	C,L
		LD	HL,TBUF
VGOL1:		DEC	BC
		LD	A,B
		OR	C
		JR	Z,VGOL2
		PUSH	HL
		CALL	NEXTL
		POP	DE
		JR	NC,VGOL1
		EX	DE,HL
VGOL2:		LD	(CUR),HL
		RET

VPGDN:		LD	BC,VROWS-2
		LD	(VCOUNT),BC
		CALL	VDOWN
		LD	HL,(CUR)
		CALL	LSTART
		LD	(TOP),HL
		JR	VREDRAW
VPGUP:		LD	BC,VROWS-2
		LD	(VCOUNT),BC
		CALL	VUP
		LD	HL,(CUR)
		CALL	LSTART
		LD	(TOP),HL
VREDRAW:	LD	A,1
		LD	(VFULL),A
		RET

; ^G: the name, the line, the lines.
VWHERE:		LD	HL,1
		LD	(VLN),HL
		DEC	HL
		LD	(VLNS),HL	;the LFs
		LD	HL,TBUF
VWHERE1:	CALL	ATEND
		JR	NC,VWHERE2
		LD	A,(HL)
		INC	HL
		CP	LF
		JR	NZ,VWHERE1
		LD	DE,(VLNS)
		INC	DE
		LD	(VLNS),DE
		PUSH	HL
		LD	DE,(CUR)
		EX	DE,HL
		OR	A
		SBC	HL,DE		;the cursor less the line after this LF
		POP	HL
		JR	C,VWHERE1	;the cursor is before it
		LD	DE,(VLNS)
		INC	DE
		LD	(VLN),DE
		JR	VWHERE1
VWHERE2:	LD	DE,TBUF		;a last line with no LF is a line too
		OR	A
		SBC	HL,DE
		ADD	HL,DE
		JR	Z,VWHERE3
		DEC	HL
		LD	A,(HL)
		CP	LF
		JR	Z,VWHERE3
		LD	HL,(VLNS)
		INC	HL
		LD	(VLNS),HL
VWHERE3:	LD	B,VROWS
		LD	C,0
		CALL	GOTO
		LD	A,'"'
		CALL	PUTC
		LD	HL,NAME
		CALL	PUTNAME
		LD	A,'"'
		CALL	PUTC
		LD	A,(VMOD)
		OR	A
		JR	Z,VWHERE4
		CALL	SAY
		DB	" [changed]",0
VWHERE4:	CALL	SAY
		DB	" line ",0
		LD	HL,(VLN)
		CALL	PUTW
		CALL	SAY
		DB	" of ",0
		LD	HL,(VLNS)
		CALL	PUTW
		CALL	VEEOL
		LD	A,1
		LD	(VSAID),A
		RET

; HL in decimal.
PUTW:		LD	(PUTWN),HL
		LD	HL,0
		LD	(PUTWN+2),HL
		LD	HL,PUTWN
		LD	A,1
		JP	PUTDEC

; ---------------------------------------------------------------------
; Changing.

; Make room for BC bytes at HL; CY (and said) when there is none.
VROOM:		LD	(VRP),HL
		LD	(VRN),BC
		LD	HL,(TEND)
		ADD	HL,BC
		JR	C,VROOM1
		LD	DE,TLIM+1
		OR	A
		SBC	HL,DE
		JR	NC,VROOM1	;past the RAM
; The bytes from the place to the end, up by BC: from the top down.
		LD	HL,(TEND)
		LD	DE,(VRP)
		OR	A
		SBC	HL,DE
		LD	B,H
		LD	C,L		;how many
		LD	HL,(TEND)
		PUSH	HL
		LD	DE,(VRN)
		ADD	HL,DE
		LD	(TEND),HL
		DEC	HL
		EX	DE,HL		;DE = the new last
		POP	HL
		DEC	HL		;HL = the old last
		LD	A,B
		OR	C
		JR	Z,VROOM2
		LDDR
VROOM2:		LD	A,1
		LD	(VMOD),A
		LD	HL,(VRP)
		OR	A
		RET
VROOM1:		LD	HL,MVFULL
		LD	(VMSG),HL
		LD	HL,(VRP)
		SCF
		RET

; Take out BC bytes at HL.
VCUT:		LD	A,B
		OR	C
		RET	Z
		LD	(VRP),HL
		ADD	HL,BC
		EX	DE,HL		;DE = past what goes
		LD	HL,(TEND)
		OR	A
		SBC	HL,DE
		LD	B,H
		LD	C,L		;the bytes after it
		EX	DE,HL
		LD	DE,(VRP)
		LD	A,B
		OR	C
		JR	Z,VCUT1
		LDIR
VCUT1:		LD	(TEND),DE
		LD	A,1
		LD	(VMOD),A
		LD	HL,(VRP)
		RET

; Character A in at the cursor, the cursor past it.
VPUTCH:		PUSH	AF
		LD	HL,(CUR)
		LD	BC,1
		CALL	VROOM
		POP	BC
		RET	C
		LD	(HL),B
		INC	HL
		LD	(CUR),HL
		RET

VDELX:		LD	HL,(CUR)
		CALL	VONELINE	;BC = the count, no further than the LF
		PUSH	BC
		LD	HL,(CUR)
		CALL	VYANKC
		POP	BC
		LD	HL,(CUR)
		CALL	VCUT
		JP	VMARK1

; BC = the count, no further than the line's end, from HL.
VONELINE:	PUSH	HL
		CALL	VTIMES
		POP	HL
		LD	DE,0
VONEL1:		CALL	ATEND
		JR	NC,VONEL2
		LD	A,(HL)
		CP	LF
		JR	Z,VONEL2
		INC	HL
		INC	DE
		DEC	BC
		LD	A,B
		OR	C
		JR	NZ,VONEL1
VONEL2:		LD	B,D
		LD	C,E
		RET

VDELBX:		CALL	VTIMES
VDELBX1:	LD	HL,(CUR)
		PUSH	HL
		CALL	LSTART
		EX	DE,HL
		POP	HL
		OR	A
		SBC	HL,DE
		JP	Z,VMARK1
		ADD	HL,DE
		DEC	HL
		LD	(CUR),HL
		PUSH	BC
		LD	BC,1
		CALL	VCUT
		POP	BC
		DEC	BC
		LD	A,B
		OR	C
		JR	NZ,VDELBX1
		JP	VMARK1

VREPL:		CALL	VKEY
		CP	ESC
		RET	Z
		LD	B,A
		LD	HL,(CUR)
		CALL	ATEND
		RET	NC
		LD	A,(HL)
		CP	LF
		RET	Z
		LD	(HL),B
		LD	A,1
		LD	(VMOD),A
		JP	VMARK1

VDEOL:		LD	HL,(CUR)
		PUSH	HL
		CALL	LEND
		POP	DE
		OR	A
		SBC	HL,DE
		LD	B,H
		LD	C,L
		EX	DE,HL
		CALL	VCUT
		JP	VMARK1

; J: the next line on the end of this one, a space between.
VJOIN:		LD	HL,(CUR)
		CALL	NEXTL
		RET	C		;no line after this one
		DEC	HL		;this one's LF
		LD	(HL),' '
		LD	(CUR),HL
		INC	HL		;the next line's leading spaces go
		PUSH	HL
		LD	BC,0
VJOIN1:		CALL	ATEND
		JR	NC,VJOIN2
		LD	A,(HL)
		CP	' '
		JR	Z,VJOIN11
		CP	09H
		JR	NZ,VJOIN2
VJOIN11:	INC	HL
		INC	BC
		JR	VJOIN1
VJOIN2:		POP	HL
		CALL	VCUT
		LD	A,1
		LD	(VMOD),A
		JP	VMARK

; dd: count lines, kept, then gone.
VDD:		CALL	VKEY
		CP	'd'
		RET	NZ
		CALL	VLINES		;HL = the first, BC = the bytes
		RET	C
		PUSH	HL
		PUSH	BC
		CALL	VYANKL
		POP	BC
		POP	HL
		CALL	VCUT
		LD	(CUR),HL	;past the last line: VFIX puts it on it
		JP	VMARK

; yy: count lines, kept.
VYY:		CALL	VKEY
		CP	'y'
		RET	NZ
		CALL	VLINES
		RET	C
		JR	VYANKL

; HL = the cursor's line, BC = the bytes of it and the count-1 after it,
; their LFs too.  CY when there is no text.
VLINES:		CALL	VTIMES
		LD	HL,(CUR)
		CALL	LSTART
		PUSH	HL
VLINES1:	PUSH	BC
		CALL	NEXTL
		POP	BC
		JR	C,VLINES2
		DEC	BC
		LD	A,B
		OR	C
		JR	NZ,VLINES1
		JR	VLINES3
VLINES2:	LD	HL,(TEND)
VLINES3:	POP	DE
		OR	A
		SBC	HL,DE
		LD	B,H
		LD	C,L
		EX	DE,HL
		LD	A,B
		OR	C
		RET	NZ
		SCF
		RET

; Keep BC bytes at HL as lines (an LF after them if they lack one).
VYANKL:		LD	A,1
		JR	VYANK
; Keep them as characters.
VYANKC:		XOR	A
VYANK:		LD	(YLINES),A
		PUSH	HL
		LD	HL,YMAX-1
		OR	A
		SBC	HL,BC
		POP	HL
		JR	NC,VYANK1
		LD	HL,MVYANK
		LD	(VMSG),HL
		RET
VYANK1:		LD	(YLEN),BC
		LD	A,B
		OR	C
		RET	Z
		LD	DE,YBUF
		LDIR
		LD	A,(YLINES)
		OR	A
		RET	Z
		DEC	DE
		LD	A,(DE)
		CP	LF
		RET	Z
		INC	DE
		LD	A,LF
		LD	(DE),A
		LD	HL,(YLEN)
		INC	HL
		LD	(YLEN),HL
		RET

; p and P: what was kept, after the cursor or before it.  Lines go after
; or before the cursor's line.
VPUTA:		LD	A,1
		JR	VPUT
VPUTB:		XOR	A
VPUT:		LD	(VAFTER),A
		LD	HL,(YLEN)
		LD	A,H
		OR	L
		RET	Z
		LD	HL,(CUR)
		LD	A,(YLINES)
		OR	A
		JR	Z,VPUT3
		CALL	LSTART
		LD	A,(VAFTER)
		OR	A
		JR	Z,VPUT4
		CALL	NEXTL
		JR	NC,VPUT4
; After the last line: at the end, an LF first if the text lacks one.
		LD	HL,(TEND)
		LD	DE,TBUF
		OR	A
		SBC	HL,DE
		ADD	HL,DE
		JR	Z,VPUT4		;no text
		DEC	HL
		LD	A,(HL)
		INC	HL
		CP	LF
		JR	Z,VPUT4
		LD	BC,1
		CALL	VROOM
		RET	C
		LD	(HL),LF
		LD	HL,(TEND)
		JR	VPUT4
VPUT3:		LD	A,(VAFTER)
		OR	A
		JR	Z,VPUT4
		CALL	ATEND
		JR	NC,VPUT4
		LD	A,(HL)
		CP	LF
		JR	Z,VPUT4
		INC	HL
VPUT4:		LD	(VPAT),HL
		CALL	VTIMES
VPUT5:		PUSH	BC
		LD	HL,(VPAT)
		LD	BC,(YLEN)
		CALL	VROOM
		POP	BC
		JR	C,VPUT6
		EX	DE,HL
		LD	HL,YBUF
		PUSH	BC
		LD	BC,(YLEN)
		LDIR
		POP	BC
		DEC	BC
		LD	A,B
		OR	C
		JR	NZ,VPUT5
VPUT6:		LD	HL,(VPAT)
		LD	(CUR),HL
		JP	VMARK

; Insert: i a I A o O, text, then ESC.
VAPPE:		CALL	VEOL
		LD	HL,(CUR)
		CALL	LEND
		LD	(CUR),HL
		JR	VINS
VINSB:		CALL	VFIRST
		JR	VINS
VAPP:		LD	HL,(CUR)
		CALL	ATEND
		JR	NC,VINS
		LD	A,(HL)
		CP	LF
		JR	Z,VINS
		INC	HL
		LD	(CUR),HL
		JR	VINS
VOPEN:		LD	HL,(CUR)
		CALL	LEND
		LD	(CUR),HL
		LD	A,LF
		CALL	VPUTCH
		JR	VINS0
VOPENB:		CALL	VBOL
		LD	A,LF
		CALL	VPUTCH
		LD	HL,(CUR)
		DEC	HL
		LD	(CUR),HL
VINS0:		CALL	VMARK
VINS:
VINS1:		LD	HL,MVINSERT
		LD	(VMSG),HL
		CALL	VSHOWI
		CALL	VKEY
		CP	ESC
		JP	Z,VINS9
		CP	CR
		JR	Z,VINSNL
		CP	BS
		JR	Z,VINSBS
		CP	DEL
		JR	Z,VINSBS
		CP	80H
		JR	NC,VINSARR
		CP	09H
		JR	Z,VINSCH
		CP	' '
		JR	C,VINS1
VINSCH:		CALL	VPUTCH
		LD	A,1
		LD	(VONE),A
		JR	VINS1
VINSNL:		LD	A,LF
		CALL	VPUTCH
		CALL	VMARK1
		LD	A,1
		LD	(VREST),A
		JR	VINS1
VINSBS:		LD	HL,(CUR)
		LD	DE,TBUF
		OR	A
		SBC	HL,DE
		JR	Z,VINS1
		ADD	HL,DE
		DEC	HL
		LD	(CUR),HL
		LD	A,(HL)
		LD	BC,1
		PUSH	AF
		CALL	VCUT
		POP	AF
		CP	LF
		LD	A,1
		JR	Z,VINSBS1
		LD	(VONE),A
		JR	VINS1
VINSBS1:	LD	(VREST),A
		JR	VINS1
VINSARR:	AND	7FH
		LD	HL,0
		LD	(VCOUNT),HL
		CP	'h'
		JR	NZ,VINSAR0
		CALL	VLEFT
		JR	VINS1
VINSAR0:	CP	'l'
		JR	NZ,VINSAR1
		LD	HL,(CUR)	;l may go onto the LF in insert
		CALL	ATEND
		JP	NC,VINS1
		LD	A,(HL)
		CP	LF
		JP	Z,VINS1
		INC	HL
		LD	(CUR),HL
		JP	VINS1
VINSAR1:	CP	'j'
		JR	NZ,VINSAR2
		CALL	VDOWN
		JP	VINS1
VINSAR2:	CP	'k'
		JP	NZ,VINS1
		CALL	VUP
		JP	VINS1
VINS9:		LD	HL,(CUR)	;back onto the last character typed
		PUSH	HL
		CALL	LSTART
		EX	DE,HL
		POP	HL
		OR	A
		SBC	HL,DE
		ADD	HL,DE
		JR	Z,VINS91
		DEC	HL
VINS91:		LD	(CUR),HL
		LD	A,1
		LD	(VSAID),A
		RET

; VSHOW without putting the cursor on a character: in insert it may sit
; past a line's last, on its LF.
VSHOWI:		LD	HL,(CUR)
		PUSH	HL
		CALL	VSHOW
		POP	HL
		LD	(CUR),HL
		CALL	COLOF
		CP	VCOLS
		JR	C,VSHOWI1
		LD	A,VCOLS-1
VSHOWI1:	PUSH	AF
		CALL	VROW
		POP	AF
		LD	C,A
		JP	GOTO

; The screen from the cursor's line down is to be drawn again; or, at
; VMARK1, this line only (a change that kept the lines).
VMARK:		LD	A,1
		LD	(VREST),A
		RET
VMARK1:		LD	A,1
		LD	(VONE),A
		RET

; ---------------------------------------------------------------------
; Finding.

VFIND:		LD	A,'/'
		CALL	VASK
		LD	A,(VLINE0)
		OR	A
		JR	Z,VNEXT		;/ alone: the last again
		LD	HL,VLINE0
		LD	DE,SPAT
		LD	BC,LINELEN
		LDIR
VNEXT:		LD	A,(SPAT)
		OR	A
		RET	Z
		LD	HL,(CUR)
		PUSH	HL
VNEXT1:		POP	HL		;from the one after the cursor, round
		CALL	ATEND
		INC	HL
		JR	C,VNEXT2
		LD	HL,TBUF
VNEXT2:		PUSH	HL
		LD	DE,(CUR)
		OR	A
		SBC	HL,DE
		JR	Z,VNEXT4	;round to where it began
		POP	HL
		PUSH	HL
		LD	DE,SPAT
VNEXT3:		LD	A,(DE)
		OR	A
		JR	Z,VNEXT5
		CALL	ATEND
		JR	NC,VNEXT1
		CP	(HL)
		JR	NZ,VNEXT1
		INC	HL
		INC	DE
		JR	VNEXT3
VNEXT4:		POP	HL
		LD	HL,MVNOTFOUND
		LD	(VMSG),HL
		RET
VNEXT5:		POP	HL
		LD	(CUR),HL
		RET

; A line typed on the status line after the character A, into VLINE0;
; empty after ESC or ^C.
VASK:		PUSH	AF
		LD	B,VROWS
		LD	C,0
		CALL	GOTO
		CALL	VEEOL
		POP	AF
		CALL	PUTC
		LD	A,1
		LD	(VSAID),A
		LD	HL,VLINE0
		LD	B,0
VASK1:		CALL	GETC
		CP	CR
		JR	Z,VASK4
		CP	ESC
		JR	Z,VASK3
		CP	CTRLC
		JR	Z,VASK3
		CP	BS
		JR	Z,VASK2
		CP	DEL
		JR	Z,VASK2
		CP	' '
		JR	C,VASK1
		LD	C,A
		LD	A,B
		CP	LINELEN-1
		JR	NC,VASK1
		LD	(HL),C
		INC	HL
		INC	B
		LD	A,C
		CALL	PUTC
		JR	VASK1
VASK2:		LD	A,B
		OR	A
		JR	Z,VASK3		;back over the prompt: given up
		DEC	HL
		DEC	B
		CALL	SAY
		DB	BS," ",BS,0
		JR	VASK1
VASK3:		LD	HL,VLINE0
VASK4:		LD	(HL),0
		RET

; ---------------------------------------------------------------------
; Ending, and the : commands.

VZZ:		CALL	VKEY
		CP	'Z'
		RET	NZ
		LD	A,(VMOD)
		OR	A
		CALL	NZ,VWRITE
		JR	VQUIT

VEX:		LD	A,':'
		CALL	VASK
		LD	HL,VLINE0
		LD	A,(HL)
		OR	A
		RET	Z
		CALL	GETDEC
		JR	C,VEX1
		LD	HL,(N32)
		LD	A,H
		OR	L
		RET	Z
		JP	VGOLINE
VEX1:		LD	DE,EXW
		CALL	VSAME
		JR	Z,VWRITE
		LD	DE,EXQ
		CALL	VSAME
		JR	Z,VQ
		LD	DE,EXQQ
		CALL	VSAME
		JR	Z,VQUIT
		LD	DE,EXWQ
		CALL	VSAME
		JR	Z,VWQ
		LD	DE,EXX
		CALL	VSAME
		JR	Z,VX
		LD	HL,MVEX
		LD	(VMSG),HL
		RET

VSAME:		LD	HL,VLINE0
		JP	SAME

EXW:		DB	"w",0
EXQ:		DB	"q",0
EXQQ:		DB	"q!",0
EXWQ:		DB	"wq",0
EXX:		DB	"x",0

VX:		LD	A,(VMOD)
		OR	A
		JR	Z,VQUIT
VWQ:		CALL	VWRITE
		JR	VQUIT
VQ:		LD	A,(VMOD)
		OR	A
		JR	Z,VQUIT
		LD	HL,MVCHANGED
		LD	(VMSG),HL
		RET
VQUIT:		LD	HL,0
		LD	(FAILTO),HL
		CALL	SAY
		DB	ESC,"[2J",ESC,"[H",0
		JP	PROMPT

; The text onto the card, its LFs CR LF again if they were so.  A failure
; comes back to VFAILED with the text as it was.
VWRITE:		CALL	WOPEN
		LD	HL,TBUF
VWRITE1:	CALL	ATEND
		JR	NC,VWRITE3
		LD	A,(HL)
		CP	LF
		JR	NZ,VWRITE2
		LD	A,(VDOS)
		OR	A
		LD	A,CR
		CALL	NZ,WBYTE
		LD	A,LF
VWRITE2:	CALL	WBYTE
		INC	HL
		JR	VWRITE1
VWRITE3:	CALL	WCLOSE
		XOR	A
		LD	(VMOD),A
		LD	B,VROWS
		LD	C,0
		CALL	GOTO
		LD	A,'"'
		CALL	PUTC
		LD	HL,NAME
		CALL	PUTNAME
		CALL	SAY
		DB	34," ",0
		LD	HL,WSIZE
		LD	A,1
		CALL	PUTDEC
		CALL	SAY
		DB	" bytes written",0
		CALL	VEEOL
		LD	A,1
		LD	(VSAID),A
		RET

; FAIL's way back into the editor: the reason on the status line.
VFAILED:	LD	(VMSG),DE
		JP	VLOOP

MVNEW:		DB	"a new file",0
MVREAD:		DB	"read",0
MVBIG:		DB	"too big to edit in this RAM",0
MVFULL:		DB	"the RAM is full",0
MVYANK:		DB	"too much to keep",0
MVINSERT:	DB	"-- insert --",0
MVNOTFOUND:	DB	"not found",0
MVEX:		DB	"not a : command here",0
MVCHANGED:	DB	"changed since written: :w, or :q! to leave it",0
