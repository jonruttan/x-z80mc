; fat.inc -- the SD card's FAT16 root directory, read and written.
;
; Everything goes through the ROM's one sector buffer.  A sector is
; changed in the buffer and marked; the ROM writes it back before it reads
; another, so FLUSH reads one to write the last.  A file is written with
; its clusters taken from the FAT as it grows and its directory entry
; last: until then the card has no such file, and a failure gives the
; clusters back.

; ---------------------------------------------------------------------
; Setup, once the ROM has read the card: SHIFT and MAXC.

FATSETUP:	LD	A,(SEC_PER_CLUS)
		OR	A
		LD	HL,MFAT
		JP	Z,FAIL
		LD	B,0
FATSET1:	RRCA
		JR	C,FATSET2
		INC	B
		JR	FATSET1
FATSET2:	LD	A,B
		LD	(SHIFT),A

; The last cluster: the sectors past the data's start, over a cluster's,
; plus one (the first is number 2); no further than the FAT has entries.
		LD	HL,DATASTART
		LD	DE,T32
		CALL	MOV32
		LD	HL,T32
		LD	DE,SD_PART_BASE
		CALL	SUB32
		LD	HL,FILESYS_SEC
		LD	DE,U32
		CALL	MOV32
		LD	HL,U32
		LD	DE,T32
		CALL	SUB32
		LD	A,(SHIFT)
		OR	A
		JR	Z,FATSET4
		LD	B,A
FATSET3:	LD	HL,U32+3
		SRL	(HL)
		DEC	HL
		RR	(HL)
		DEC	HL
		RR	(HL)
		DEC	HL
		RR	(HL)
		DJNZ	FATSET3
FATSET4:	LD	HL,(U32+2)
		LD	A,H
		OR	L
		LD	HL,0FFF6H	;past 16 bits: FAT16's last
		JR	NZ,FATSET5
		LD	HL,(U32)
		INC	HL
FATSET5:	LD	(MAXC),HL
		LD	A,(SEC_PER_FAT+1)	;256 entries a FAT sector
		OR	A
		JR	NZ,FATSET6
		LD	A,(SEC_PER_FAT)
		LD	D,A
		LD	E,0
		DEC	DE
		OR	A
		SBC	HL,DE
		JR	C,FATSET6
		LD	(MAXC),DE
FATSET6:	LD	HL,2
		LD	(HINT),HL
		XOR	A
		LD	(WACTIVE),A
		JP	FATCLEAN

; ---------------------------------------------------------------------
; Card sectors.

; Card sector BCDE into the buffer.
READSEC:	CALL	VSD_READ_SEC
		RET	Z
		LD	HL,MREAD
		JP	FAIL

; The sector at HL into the buffer.
READAT:		CALL	LOAD32
		JR	READSEC

; Mark the buffer changed.
DIRTY:		LD	A,0FFH
		LD	(DIRTY_DATA),A
		RET

; Write the buffer if it is changed, by the ROM's SD_WRITE_SEC, which
; clears DIRTY_DATA when the card has taken it.
FLUSH:		LD	A,(DIRTY_DATA)
		OR	A
		RET	Z
		LD	HL,SEC_PTR
		CALL	LOAD32
		LD	HL,(WRITEAT)
		CALL	CALLHL
		LD	A,(DIRTY_DATA)
		OR	A
		RET	Z
		LD	HL,MWRITE
		JP	FAIL

CALLHL:		JP	(HL)

; The buffer to be the sector at HL, changed: written at the next FLUSH
; or read.
BUFFOR:		LD	DE,SEC_PTR
		CALL	MOV32
		JR	DIRTY

; The buffer written, then the FAT's changes, made in its first copy, into
; the others.  FATSYNC reads each sector of FAT1 into the buffer and writes
; it as the other copy's; a dirty FAT1 sector left there would be read
; back as the one held and go only to the copy.
SYNC:		CALL	FLUSH
		CALL	FATSYNC
		JR	FLUSH

FATSYNC:	LD	HL,(FHI)
		LD	DE,(FLO)
		OR	A
		SBC	HL,DE
		RET	C		;nothing changed
FATSYNC1:	LD	A,1
FATSYNC2:	LD	(SCOPY),A
		LD	HL,FAT_COPIES
		CP	(HL)
		JR	NC,FATSYNC3
		LD	HL,(FLO)	;the first copy's sector in the buffer
		XOR	A
		CALL	FATSECN
		CALL	READAT
		LD	HL,(FLO)
		LD	A,(SCOPY)
		CALL	FATSECN
		CALL	BUFFOR		;as this copy's
		CALL	FLUSH
		LD	A,(SCOPY)
		INC	A
		JR	FATSYNC2
FATSYNC3:	LD	HL,(FLO)
		INC	HL
		LD	(FLO),HL
		LD	DE,(FHI)
		OR	A
		SBC	HL,DE
		JR	Z,FATSYNC1
		JR	C,FATSYNC1
FATCLEAN:	LD	HL,0FFFFH
		LD	(FLO),HL
		INC	HL
		LD	(FHI),HL
		RET

; ---------------------------------------------------------------------
; The root directory, an entry at a time.  HL = the entry, in the sector
; buffer; CY past the last.  Nothing else may read the card in between.

DIRFIRST:	LD	HL,DIR_SECTOR
		LD	DE,DSEC
		CALL	MOV32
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
		CALL	READAT
		LD	HL,SD_RAM_BUFFER
		LD	(DPTR),HL
DIRHERE:	LD	HL,(DPTR)
		OR	A
		RET

; A file's entry, by kind: Z for a file or a directory a person named,
; NZ for an entry that is no file (unused, deleted, a long name's part,
; the volume's label).  HL = the entry, kept.
ISFILE:		LD	A,(HL)
		OR	A
		JR	Z,ISFILE1
		CP	0E5H
		JR	Z,ISFILE1
		PUSH	HL
		LD	DE,11
		ADD	HL,DE
		LD	A,(HL)
		POP	HL
		AND	08H		;a label, or (with 0F) a long name's part
		RET
ISFILE1:	OR	1
		RET

; Find the file NAME.  Z when found: ESEC and EPTR are its entry, EATTR
; its attributes, EFIRST its first cluster.  Either way FSEC and FPTR are
; the first free entry, FPTR 0 when there is none.
FIND:		LD	HL,0
		LD	(FPTR),HL
		CALL	DIRFIRST
FIND1:		JR	C,FIND5
		LD	A,(HL)
		OR	A
		JR	Z,FIND4		;the directory's end: free, and nothing past it
		CP	0E5H
		JR	Z,FIND3
		CALL	ISFILE
		JR	NZ,FIND2
		PUSH	HL
		LD	DE,NAME
		LD	B,11
FINDCMP:	LD	A,(DE)
		CP	(HL)
		JR	NZ,FINDNOT
		INC	HL
		INC	DE
		DJNZ	FINDCMP
		POP	HL
		LD	(EPTR),HL
		LD	DE,11
		ADD	HL,DE
		LD	A,(HL)
		LD	(EATTR),A
		LD	DE,26-11
		ADD	HL,DE
		LD	E,(HL)
		INC	HL
		LD	D,(HL)
		LD	(EFIRST),DE
		LD	HL,DSEC
		LD	DE,ESEC
		CALL	MOV32
		XOR	A
		RET
FINDNOT:	POP	HL
FIND2:		CALL	DIRNEXT
		JR	FIND1
FIND3:		CALL	FREEHERE
		JR	FIND2
FIND4:		CALL	FREEHERE
FIND5:		OR	1
		RET

; The entry at HL is free: the first such is kept.
FREEHERE:	LD	A,(FPTR+1)
		OR	A
		RET	NZ
		LD	(FPTR),HL
		PUSH	HL
		LD	HL,DSEC
		LD	DE,FSEC
		CALL	MOV32
		POP	HL
		RET

; The found entry back in the buffer: HL = it.
ENTRY:		LD	HL,ESEC
		CALL	READAT
		LD	HL,(EPTR)
		RET

; ---------------------------------------------------------------------
; The FAT: 256 entries of two bytes a sector, FAT_COPIES copies.  Only
; the first is changed here; SYNC copies what changed into the others.

; DE = the entry of cluster CLUS.
GETFAT:		LD	HL,(CLUS)
		CALL	FATSEC
		LD	E,(HL)
		INC	HL
		LD	D,(HL)
		RET

; The entry of cluster HL becomes DE.
SETFAT:		PUSH	DE
		PUSH	HL
		CALL	FATSEC
		POP	BC
		POP	DE
		LD	(HL),E
		INC	HL
		LD	(HL),D
		CALL	DIRTY
		LD	E,B		;its FAT sector, inside FLO..FHI
		LD	D,0
		LD	HL,(FLO)
		OR	A
		SBC	HL,DE
		JR	C,SETFAT1
		LD	(FLO),DE
SETFAT1:	LD	HL,(FHI)
		OR	A
		SBC	HL,DE
		RET	NC
		LD	(FHI),DE
		RET

; The first copy's sector for cluster HL into the buffer; HL = the
; entry's address.
FATSEC:		PUSH	HL
		LD	L,H
		LD	H,0
		XOR	A
		CALL	FATSECN
		CALL	READAT
		POP	HL
		LD	H,0
		ADD	HL,HL
		LD	DE,SD_RAM_BUFFER
		ADD	HL,DE
		RET

; HL = T32 = the card sector of copy A's FAT sector HL.
FATSECN:	OR	A
		JR	Z,FATSECN2
		LD	B,A
		LD	DE,(SEC_PER_FAT)
FATSECN1:	ADD	HL,DE
		DJNZ	FATSECN1
FATSECN2:	LD	(T32),HL
		LD	HL,0
		LD	(T32+2),HL
		LD	HL,T32
		LD	DE,FAT1START
		CALL	ADD32
		LD	HL,T32
		RET

; Give back the chain that starts at cluster HL.
FREECHAIN:	LD	(CLUS),HL
FREECH1:	LD	HL,(CLUS)
		LD	DE,2
		OR	A
		SBC	HL,DE
		RET	C		;0 or 1: no cluster
		LD	HL,(CLUS)
		LD	DE,0FFF8H
		OR	A
		SBC	HL,DE
		RET	NC		;the chain's end, or a bad cluster
		CALL	GETFAT
		PUSH	DE
		LD	HL,(CLUS)
		LD	DE,0
		CALL	SETFAT
		POP	HL
		LD	(CLUS),HL
		JR	FREECH1

; A free cluster for the file being written, linked to its last one and
; marked as the chain's end.  CLUS = it.
ALLOC:		LD	HL,(HINT)
		LD	DE,(MAXC)
		EX	DE,HL
		OR	A
		SBC	HL,DE
		EX	DE,HL
		JR	NC,ALLOC0	;the hint is past the last: from the first
		LD	HL,2
ALLOC0:		LD	(CLUS),HL
		LD	HL,(MAXC)
		DEC	HL
		LD	(COUNT),HL	;clusters 2..MAXC
ALLOC1:		CALL	GETFAT
		LD	A,D
		OR	E
		JR	Z,ALLOC3
		LD	HL,(COUNT)
		DEC	HL
		LD	(COUNT),HL
		LD	A,H
		OR	L
		LD	HL,MFULL
		JP	Z,FAIL
		LD	HL,(CLUS)
		LD	DE,(MAXC)
		OR	A
		SBC	HL,DE
		LD	HL,(CLUS)
		INC	HL
		JR	C,ALLOC2
		LD	HL,2
ALLOC2:		LD	(CLUS),HL
		JR	ALLOC1
ALLOC3:		LD	HL,(CLUS)
		LD	DE,0FFFFH
		CALL	SETFAT
		LD	HL,(WLAST)
		LD	A,H
		OR	L
		JR	Z,ALLOC4
		LD	DE,(CLUS)
		CALL	SETFAT
		JR	ALLOC5
ALLOC4:		LD	HL,(CLUS)
		LD	(WFIRST),HL
ALLOC5:		LD	HL,(CLUS)
		LD	(WLAST),HL
		INC	HL
		LD	(HINT),HL
		RET

; WSEC = the first sector of cluster CLUS.
CLUSSEC:	LD	HL,(CLUS)
		DEC	HL
		DEC	HL
		LD	(WSEC),HL
		LD	HL,0
		LD	(WSEC+2),HL
		LD	A,(SHIFT)
		OR	A
		JR	Z,CLUSSEC2
		LD	B,A
CLUSSEC1:	LD	HL,WSEC
		SLA	(HL)
		INC	HL
		RL	(HL)
		INC	HL
		RL	(HL)
		INC	HL
		RL	(HL)
		DJNZ	CLUSSEC1
CLUSSEC2:	LD	HL,WSEC
		LD	DE,DATASTART
		JP	ADD32

; ---------------------------------------------------------------------
; Writing a file: WOPEN, WBYTE for each byte, WCLOSE.  NAME is the file;
; one that is there already keeps its entry and is given the new chain,
; and its old chain goes back only once the new one is whole.

WOPEN:		CALL	FIND
		LD	A,0
		JR	NZ,WOPEN1
		LD	A,(EATTR)
		AND	11H		;read only, or a directory
		LD	HL,MRDONLY
		JP	NZ,FAIL
		LD	A,1
		JR	WOPEN2
WOPEN1:		LD	HL,(FPTR)
		LD	A,H
		OR	L
		LD	HL,MDIRFULL
		JP	Z,FAIL
		XOR	A
WOPEN2:		LD	(WEXIST),A
		LD	HL,0
		LD	(WFIRST),HL
		LD	(WLAST),HL
		LD	(WSIZE),HL
		LD	(WSIZE+2),HL
		LD	(WPOS),HL
		XOR	A
		LD	(WLEFT),A
		INC	A
		LD	(WACTIVE),A
		RET

; Byte A onto the file.  BC, DE, HL kept.
WBYTE:		PUSH	HL
		PUSH	DE
		PUSH	BC
		LD	HL,(WPOS)
		LD	DE,WBUF
		ADD	HL,DE
		LD	(HL),A
		LD	HL,WSIZE
		CALL	INC32
		LD	HL,(WPOS)
		INC	HL
		LD	(WPOS),HL
		LD	A,H
		CP	2		;512
		CALL	Z,WSECT
		POP	BC
		POP	DE
		POP	HL
		RET

; WBUF, filled whole by the caller, onto the file.  WPOS must be 0.
WFULL:		LD	DE,512
		LD	HL,WSIZE
		CALL	ADDDE32

; WBUF onto the file's next sector.
WSECT:		LD	A,(WLEFT)
		OR	A
		JR	NZ,WSECT1
		CALL	ALLOC
		CALL	CLUSSEC
		LD	A,(SEC_PER_CLUS)
WSECT1:		DEC	A
		LD	(WLEFT),A
		CALL	FLUSH		;what the buffer held, then WBUF is it
		LD	HL,WBUF
		LD	DE,SD_RAM_BUFFER
		LD	BC,512
		LDIR
		LD	HL,WSEC
		CALL	BUFFOR
		LD	HL,WSEC
		CALL	INC32
		LD	HL,0
		LD	(WPOS),HL
		RET

; The last sector, then the entry.
WCLOSE:		LD	HL,(WPOS)
		LD	A,H
		OR	L
		JR	Z,WCLOSE2
		LD	DE,WBUF
		ADD	HL,DE
WCLOSE1:	LD	(HL),0
		INC	HL
		LD	A,H
		CP	HIGH (WBUF+512)
		JR	NZ,WCLOSE1
		LD	A,L
		CP	LOW (WBUF+512)
		JR	NZ,WCLOSE1
		CALL	WSECT
WCLOSE2:	LD	A,(WEXIST)
		OR	A
		JR	Z,WCLOSE3
		CALL	ENTRY
		LD	DE,26
		ADD	HL,DE
		EX	DE,HL
		JR	WCLOSE5
WCLOSE3:	LD	HL,FSEC
		CALL	READAT
		LD	DE,(FPTR)
		LD	HL,NAME
		LD	BC,11
		LDIR
		LD	A,20H		;archive
		LD	(DE),A
		INC	DE
		LD	B,14		;no times, no dates
		XOR	A
WCLOSE4:	LD	(DE),A
		INC	DE
		DJNZ	WCLOSE4
WCLOSE5:	LD	HL,WFIRST
		LDI
		LDI
		LD	HL,WSIZE
		LD	BC,4
		LDIR
		CALL	DIRTY
		XOR	A
		LD	(WACTIVE),A
		LD	A,(WEXIST)
		OR	A
		LD	HL,(EFIRST)
		CALL	NZ,FREECHAIN
		JP	SYNC

; After a failure: the clusters taken go back.
WABORT:		LD	A,(WACTIVE)
		OR	A
		RET	Z
		XOR	A
		LD	(WACTIVE),A
		LD	HL,(WFIRST)
		CALL	FREECHAIN
		JP	SYNC

; ---------------------------------------------------------------------
; Reading a file, through the ROM: ROPEN, then RSECT for each sector.

; Open the file RNAME.  Z when not found.  RSIZE = its size.
ROPEN:		LD	HL,RFCB
		LD	(FCB_PTR),HL
		CALL	VSD_OPEN
		RET	Z
		LD	HL,RFCB+SB_SIZE
		LD	DE,RSIZE
		CALL	MOV32
		OR	1
		RET

; Sector HL of the open file into the buffer.
RSECT:		LD	(LOGICAL_SEC),HL
		LD	HL,RFCB
		LD	(FCB_PTR),HL
		JP	VDISK_READ

; ---------------------------------------------------------------------
; Four-byte numbers, low byte first.

; BCDE = the 4 bytes at HL.
LOAD32:		LD	E,(HL)
		INC	HL
		LD	D,(HL)
		INC	HL
		LD	C,(HL)
		INC	HL
		LD	B,(HL)
		RET

; The 4 bytes at HL to DE.
MOV32:		LD	BC,4
		LDIR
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

; Z when the 4 bytes at HL are 0.
ZERO32:		LD	A,(HL)
		INC	HL
		OR	(HL)
		INC	HL
		OR	(HL)
		INC	HL
		OR	(HL)
		RET
