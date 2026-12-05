; AUDREY.COM -- the Audrey tribute exhibit.
;
; Reads SLIDES.TXT from the current directory and shows 640x480 BMP slides
; (8-bit with a palette, or 24-bit) full screen in VESA mode 0111h (640x480,
; 16-bit color), using banked writes at A000h. Runs by itself when nobody
; touches it; the Audrey's hard buttons open "apps", the knob changes
; channels, as on the original Audrey.
;
; SLIDES.TXT, one slide per line:   BUTTON  SECONDS  FILE.BMP  [STRIP.BMP]
;   BUTTON is MAIL, BROWSER, ADDRESS, DATEBOOK (or CALENDAR), ACTIONS (or
;   SETUP), CHANNEL, HOME, or - for none.
;   Pressing a button shows the first slide marked with it. Turning the knob
;   goes to the next or previous CHANNEL slide; pressing it goes to the HOME
;   slide (or the first slide, if none is marked HOME).
;   STRIP.BMP, if given, is shown first for about 2.5 seconds: the channel
;   with the filmstrip popped up, as when Audrey's knob turned.
;   Lines starting with ; are comments.
;   IDLE SECONDS on a line of its own (default 60): after a visitor's last
;   touch, how long Audrey waits before going back to the slideshow.
;   TOUCH 1 (default) or TOUCH 0: whether a tap on the touchscreen counts
;   as a touch (through the DOS mouse driver).
;
; Two modes. Slideshow: nobody is using Audrey, and she shows every slide
; in turn for its SECONDS. The first touch (any button, the knob, or a tap)
; only wakes her: the HOME slide comes up. Awake: the buttons open their
; slides, the knob changes channels and pressing it goes HOME; a tap just
; keeps her awake. After IDLE seconds untouched, the slideshow starts again
; from the first slide.
;
; Keys (from BUTTONS.COM and the knob, measured on this Audrey 2026-12-05):
;   F3 Mail, F4 Browser, F5 Address, F6 Datebook, F7 Actions,
;   knob turn: Down/Up = next/previous channel, knob push: Enter = home.
;   Esc (IR keyboard) stops the program for maintenance.
;
; Errors are shown on screen, never hidden: a bad SLIDES.TXT stops with the
; line number; a missing or wrong slide shows a message for 5 seconds and
; the show moves on.
;
; Sound: Audrey's own interface sounds, the original 3Com WAVs on the card:
; WAKEUP.WAV when the show starts, MENUOPEN.WAV for a chapter button,
; SCROLLDN.WAV / SCROLLUP.WAV for the knob. They go to the Sound Blaster
; named in BLASTER (default A220 I7 D1 H5) by single-cycle DMA, in the
; background: on a Sound Blaster 16 (DSP 4.x) any PCM WAV, 8- or 16-bit,
; mono or stereo; on an older one, 8-bit mono only. The program does not hook the sound IRQ (on the Audrey, IRQ 7
; is the parallel port that BUTTONS.COM uses); it clears the DSP's status
; before each sound instead. No Sound Blaster, or a missing sound file,
; just means silence. AUDREY /S prints what it found and exits.
;
; Build: nasm -f bin -o AUDREY.COM AUDREY.ASM

        bits 16
        cpu 386
        org 100h

MAXSLIDES   equ 64
ENTRY       equ 36                  ; chapter(1) pad(1) ticks(2) name(13) pad(3) strip(13) pad(3)
STRIPNAME   equ 20
HOLDTICKS   equ 1092                ; 60 s idle after a visitor's press, then home
STRIPTICKS  equ 46                  ; the filmstrip stays up ~2.5 s
NAVGAP      equ 6                   ; ignore knob events closer than ~0.33 s
CHANNEL     equ 6                   ; chapter number of CHANNEL slides
HOME        equ 7                   ; the knob push comes back here
CHUNKROWS   equ 8
ROWBYTES    equ 1920                ; 640 * 3, the widest row
MODE        equ 0111h
NSOUNDS     equ 4
SND_WAKE    equ 0
SND_MENU    equ 1
SND_NEXT    equ 2
SND_PREV    equ 3

start:
        cld
        mov ah, 4Ah                     ; keep 64 KiB; sounds get their own block
        mov bx, 1000h
        int 21h
        call parse_blaster
        call check_args
        cmp byte [diag], 0
        je .run
        call sound_init                 ; AUDREY /S: report and exit
        call sound_report
        call sound_test
        call sound_done
        mov ax, 4C00h
        int 21h
.run:
        call load_playlist
        jc fatal
        call init_video
        jc fatal
        call sound_init
        call touch_init
        call set_gfx
        jc fatal
        mov ax, SND_WAKE
        call play
        mov word [cur], 0
        mov byte [held], 0
        mov byte [stripdone], 0

show_loop:
        mov bx, [cur]                   ; the filmstrip first, if the slide has one
        call entry_addr
        mov byte [phase], 0
        lea dx, [di+4]
        cmp byte [di+STRIPNAME], 0
        je .pick
        cmp byte [stripdone], 0
        jne .pick
        mov byte [phase], 1
        lea dx, [di+STRIPNAME]
.pick:  call show_file
        jnc .shown
        call show_error
        call set_gfx
        jc fatal
        cmp byte [phase], 0
        jne .strip_done                 ; a bad strip: still show the channel
        call next_index
        jmp show_loop

.shown:
        call flush_keys
        call now
        mov [last], eax
        mov ebx, STRIPTICKS
        cmp byte [phase], 0
        jne .set_deadline
        mov bx, [cur]
        call entry_addr
        movzx ebx, word [di+2]
        cmp byte [held], 0
        je .set_deadline
        movzx ebx, word [holdticks]     ; a visitor's choice: the idle time
.set_deadline:
        add eax, ebx
        mov [deadline], eax

wait_loop:
        call poll_touch                 ; a tap on the screen
        jnc .keys
        cmp byte [held], 0
        je .wake
        cmp byte [phase], 0             ; awake: a tap keeps Audrey awake
        jne wait_loop
        call now
        movzx ebx, word [holdticks]
        add eax, ebx
        mov [deadline], eax
        jmp wait_loop
.keys:
        mov ah, 01h
        int 16h
        jz .no_key
        mov ah, 00h
        int 16h
        cmp ah, 01h                     ; Esc: stop for maintenance
        je quit
        cmp byte [held], 0
        jne .awake
.wake:                                  ; slideshow: the first touch only
        call home_index                 ; wakes Audrey, at the welcome screen
        mov byte [held], 1
        mov byte [stripdone], 0
        call now
        mov [navtick], eax
        mov ax, SND_MENU
        call play
        jmp show_loop
.awake:
        cmp ah, 3Dh                     ; F3..F7: chapter buttons
        jb .not_chapter
        cmp ah, 41h
        ja .not_chapter
        sub ah, 3Ch                     ; 1..5
        mov al, ah
        call find_chapter
        jc wait_loop
        mov [cur], bx
        mov byte [held], 1
        mov byte [stripdone], 0
        mov ax, SND_MENU
        call play
        jmp show_loop
.not_chapter:
        cmp ah, 50h                     ; knob turn: Down
        je .next
        cmp ah, 1Ch                     ; knob push: Enter = home
        je .home
        cmp ah, 48h                     ; knob turn: Up
        je .prev
        jmp wait_loop
.next:
        call nav_allowed
        jc wait_loop
        mov ax, 1
        call step_channel
        mov byte [held], 1
        mov byte [stripdone], 0
        mov ax, SND_NEXT
        call play
        jmp show_loop
.home:
        call nav_allowed
        jc wait_loop
        call home_index
        mov byte [held], 1
        mov byte [stripdone], 0
        mov ax, SND_MENU
        call play
        jmp show_loop
.prev:
        call nav_allowed
        jc wait_loop
        mov ax, -1
        call step_channel
        mov byte [held], 1
        mov byte [stripdone], 0
        mov ax, SND_PREV
        call play
        jmp show_loop

.no_key:
        sti
        hlt                             ; idle until the next interrupt
        call now
        cmp eax, [last]
        jae .no_wrap
        mov [deadline], eax             ; the tick count wrapped at midnight
.no_wrap:
        mov [last], eax
        cmp eax, [deadline]
        jb wait_loop
        cmp byte [phase], 0
        jne show_loop.strip_done
        cmp byte [held], 0
        jne .idle_home
        call next_index
        mov byte [stripdone], 0
        jmp show_loop
.idle_home:                             ; left alone: back to the slideshow,
        mov word [cur], 0               ; from the top
        mov byte [held], 0
        mov byte [stripdone], 0
        jmp show_loop

show_loop.strip_done:                   ; the filmstrip drops away: the channel
        mov byte [stripdone], 1
        jmp show_loop

quit:
        call sound_done
        mov ax, 0003h
        int 10h
        mov dx, s_quit
        call puts
        mov ax, 4C00h
        int 21h

fatal:                                  ; dx = message, already in text mode
        push dx
        call sound_done
        pop dx
        call puts
        mov ax, 4C01h
        int 21h

; ---------------------------------------------------------------- sound

; BLASTER=A220 I7 D1 ... from the environment; defaults stay if it is absent
parse_blaster:
        push es
        mov es, [2Ch]                   ; environment segment, from the PSP
        xor di, di
.var:   cmp byte [es:di], 0
        je .done
        mov si, s_blasterenv
        mov bx, di
.cmp:   mov al, [si]
        or al, al
        jz .found
        cmp al, [es:bx]
        jne .skipvar
        inc si
        inc bx
        jmp .cmp
.skipvar:
        cmp byte [es:di], 0
        je .nextvar
        inc di
        jmp .skipvar
.nextvar:
        inc di
        jmp .var
.found: mov al, [es:bx]
        or al, al
        jz .done
        inc bx
        or al, 20h
        cmp al, 'a'
        je .port
        cmp al, 'i'
        je .irq
        cmp al, 'd'
        je .dma
        cmp al, 'h'
        je .hdma
        jmp .found
.hdma:  call env_number10
        mov [sbhdma], al
        jmp .found
.port:  call env_number16
        mov [sbport], ax
        jmp .found
.irq:   call env_number10
        mov [sbirq], al
        jmp .found
.dma:   call env_number10
        mov [sbdma], al
        jmp .found
.done:  pop es
        ret

; ax = hex number at es:bx
env_number16:
        xor ax, ax
.next:  mov dl, [es:bx]
        cmp dl, '0'
        jb .end
        cmp dl, '9'
        jbe .digit
        or dl, 20h
        cmp dl, 'a'
        jb .end
        cmp dl, 'f'
        ja .end
        sub dl, 'a' - 10 - '0'
.digit: sub dl, '0'
        shl ax, 4
        or al, dl
        inc bx
        jmp .next
.end:   ret

; ax = decimal number at es:bx
env_number10:
        xor ax, ax
.next:  mov dl, [es:bx]
        cmp dl, '0'
        jb .end
        cmp dl, '9'
        ja .end
        sub dl, '0'
        push dx
        mov dx, 10
        mul dx
        pop dx
        xor dh, dh
        add ax, dx
        inc bx
        jmp .next
.end:   ret

check_args:
        mov si, 81h
        movzx cx, byte [80h]
        jcxz .done
.next:  lodsb
        cmp al, '/'
        jne .loop
        mov al, [si]
        or al, 20h
        cmp al, 's'
        jne .loop
        mov byte [diag], 1
.loop:  loop .next
.done:  ret

sound_init:
        mov byte [sound_ok], 0
        mov byte [sndstate], 1
        cmp byte [sbdma], 3
        ja .off
        mov byte [sndstate], 2
        call dsp_reset
        jc .off
        mov al, 0E1h                    ; DSP version
        call dsp_write
        jc .off
        call dsp_read
        jc .off
        mov [dspmajor], al
        call dsp_read
        jc .off
        mov [dspminor], al
        mov byte [sb16], 0              ; SB16: DSP 4.x and a 16-bit DMA 5-7
        cmp byte [dspmajor], 4
        jb .not16
        cmp byte [sbhdma], 5
        jb .not16
        cmp byte [sbhdma], 7
        ja .not16
        mov byte [sb16], 1
.not16:
        mov byte [sndstate], 3
        mov ah, 48h                     ; 128 KiB for the sounds
        mov bx, 2000h
        int 21h
        jc .off
        movzx eax, ax
        shl eax, 4
        mov [sndnext], eax
        add eax, 20000h
        mov [sndend], eax
        xor bx, bx
.load:  push bx
        call load_sound
        pop bx
        inc bx
        cmp bx, NSOUNDS
        jb .load
        mov al, 0D1h                    ; speaker on
        call dsp_write
        mov byte [sound_ok], 1
        mov byte [sndstate], 4
.off:   ret

dsp_reset:
        mov dx, [sbport]
        add dx, 6
        mov al, 1
        out dx, al
        mov cx, 100
.hold:  in al, dx
        loop .hold
        xor al, al
        out dx, al
        mov cx, 0FFFFh
.wait:  mov dx, [sbport]
        add dx, 0Eh
        in al, dx
        test al, 80h
        jz .again
        sub dx, 4
        in al, dx
        cmp al, 0AAh
        je .ok
.again: loop .wait
        stc
        ret
.ok:    clc
        ret

; writes al to the DSP; CF on timeout
dsp_write:
        push cx
        push dx
        push ax
        mov dx, [sbport]
        add dx, 0Ch
        mov cx, 0FFFFh
.wait:  in al, dx
        test al, 80h
        jz .ready
        loop .wait
        pop ax
        pop dx
        pop cx
        stc
        ret
.ready: pop ax
        out dx, al
        pop dx
        pop cx
        clc
        ret

; al = byte from the DSP; CF on timeout
dsp_read:
        push cx
        push dx
        mov dx, [sbport]
        add dx, 0Eh
        mov cx, 0FFFFh
.wait:  in al, dx
        test al, 80h
        jnz .ready
        loop .wait
        pop dx
        pop cx
        stc
        ret
.ready: sub dx, 4
        in al, dx
        pop dx
        pop cx
        clc
        ret

; loads sound bx (a PCM WAV) into the sound block, word-aligned and inside
; one 64 KiB DMA page. With a Sound Blaster 16: 8- or 16-bit, mono or
; stereo. Older Sound Blasters: 8-bit mono only. Any problem leaves the sound
; unloaded (silent). Entry, 16 bytes: lin(4) len(2) rate(2) bits16(1)
; stereo(1) tc(1) ok(1)
load_sound:
        mov di, bx
        shl di, 4
        add di, sndtab
        shl bx, 1
        mov dx, [sndnames+bx]
        mov ax, 3D00h
        int 21h
        jc .ret
        mov [shandle], ax
        mov bx, ax
        mov ah, 3Fh
        mov cx, 12
        mov dx, wavhdr
        int 21h
        jc .close
        cmp ax, 12
        jne .close
        cmp dword [wavhdr], 'RIFF'
        jne .close
        cmp dword [wavhdr+8], 'WAVE'
        jne .close
        mov byte [gotfmt], 0
.chunk: mov ah, 3Fh
        mov bx, [shandle]
        mov cx, 8
        mov dx, wavhdr
        int 21h
        jc .close
        cmp ax, 8
        jne .close
        mov eax, [wavhdr+4]
        mov [clen], eax
        cmp dword [wavhdr], 'fmt '
        je .fmt
        cmp dword [wavhdr], 'data'
        je .data
.skip:  mov eax, [clen]                 ; skip the chunk (padded to even)
        inc eax
        and al, 0FEh
        mov dx, ax
        shr eax, 16
        mov cx, ax
        mov ax, 4201h
        mov bx, [shandle]
        int 21h
        jc .close
        jmp .chunk
.fmt:   cmp dword [clen], 16
        jb .close
        mov ah, 3Fh
        mov bx, [shandle]
        mov cx, 16
        mov dx, wavfmt
        int 21h
        jc .close
        cmp ax, 16
        jne .close
        cmp word [wavfmt], 1            ; PCM
        jne .close
        mov ax, [wavfmt+2]              ; channels
        cmp ax, 1
        jb .close
        cmp ax, 2
        ja .close
        dec al
        mov [di+9], al                  ; stereo
        mov ax, [wavfmt+14]             ; bits per sample
        cmp ax, 8
        je .bits_ok
        cmp ax, 16
        jne .close
.bits_ok:
        cmp al, 16
        sete [di+8]                     ; 16-bit
        cmp byte [sb16], 0
        jne .format_ok
        cmp byte [di+8], 0              ; an older Sound Blaster: 8-bit mono
        jne .close
        cmp byte [di+9], 0
        jne .close
.format_ok:
        mov ecx, [wavfmt+4]             ; sample rate
        cmp ecx, 4000
        jb .close
        cmp ecx, 44100
        ja .close
        mov [di+6], cx
        mov eax, 1000000
        xor edx, edx
        div ecx
        neg al                          ; time constant = 256 - 1000000/rate
        mov [di+10], al
        mov byte [gotfmt], 1
        sub dword [clen], 16
        jmp .skip
.data:  cmp byte [gotfmt], 0
        je .close
        mov eax, [clen]
        and al, 0FCh                    ; whole 16-bit stereo frames
        or eax, eax
        jz .close
        cmp eax, 0FFFCh
        jbe .len_ok
        mov eax, 0FFFCh
.len_ok:
        mov [di+4], ax
        movzx ecx, ax
        mov edx, [sndnext]
        inc edx                         ; word-aligned, for 16-bit DMA
        and dl, 0FEh
        mov ebx, edx
        and ebx, 0FFFFh
        add ebx, ecx
        cmp ebx, 10000h
        jbe .page_ok
        add edx, 0FFFFh                 ; start at the next 64 KiB page
        and edx, 0FFFF0000h
.page_ok:
        mov ebx, edx
        add ebx, ecx
        cmp ebx, [sndend]
        ja .close
        mov [di], edx
        mov [sndnext], ebx
        mov eax, edx
        shr eax, 4
        and dx, 0Fh
        mov bx, [shandle]
        push ds
        mov ds, ax
        mov ah, 3Fh
        int 21h
        pop ds
        jc .close
        cmp ax, [di+4]
        jne .close
        mov byte [di+11], 1
.close: mov ah, 3Eh
        mov bx, [shandle]
        int 21h
.ret:   ret

; plays sound ax in the background, cutting off any sound still playing
play:
        cmp byte [sound_ok], 0
        je .ret
        mov di, ax
        shl di, 4
        add di, sndtab
        cmp byte [di+11], 0
        je .ret
        call sound_stop
        mov ecx, [di]                   ; linear address
        mov bx, [di+4]                  ; length in bytes
        cmp byte [di+8], 0
        jne .dma16

        movzx dx, byte [sbdma]          ; 8-bit: DMA channel 0-3
        mov al, dl
        or al, 4
        out 0Ah, al                     ; mask
        out 0Ch, al                     ; reset the byte flip-flop
        mov al, 48h
        or al, dl
        out 0Bh, al                     ; single, increment, memory to device
        mov si, dx
        shl dx, 1                       ; address register 0, 2, 4 or 6
        mov al, cl
        out dx, al
        mov al, ch
        out dx, al
        push dx
        movzx dx, byte [pagetab+si]
        mov eax, ecx
        shr eax, 16
        out dx, al                      ; page: address bits 16-23
        pop dx
        inc dx                          ; count register
        mov ax, bx
        dec ax
        out dx, al
        mov al, ah
        out dx, al
        mov ax, si
        out 0Ah, al                     ; unmask
        jmp .dsp

.dma16: movzx si, byte [sbhdma]         ; 16-bit: DMA channel 5-7
        sub si, 4                       ; 1-3 on the second controller
        mov ax, si
        or al, 4
        out 0D4h, al                    ; mask
        out 0D8h, al                    ; reset the byte flip-flop
        mov ax, si
        or al, 48h
        out 0D6h, al                    ; single, increment, memory to device
        mov dx, si
        shl dx, 2
        add dx, 0C0h                    ; address register C4h, C8h or CCh
        mov eax, ecx
        shr eax, 1                      ; word address
        out dx, al
        mov al, ah
        out dx, al
        push dx
        movzx dx, byte [pagetab16+si]
        mov eax, ecx
        shr eax, 16
        and al, 0FEh
        out dx, al                      ; page: address bits 17-23
        pop dx
        add dx, 2                       ; count register (words)
        mov ax, bx
        shr ax, 1
        dec ax
        out dx, al
        mov al, ah
        out dx, al
        mov ax, si
        out 0D4h, al                    ; unmask

.dsp:   cmp byte [sb16], 0
        jne .dsp16
        mov al, 40h                     ; older Sound Blaster: time constant
        call dsp_write
        mov al, [di+10]
        call dsp_write
        mov al, 14h                     ; 8-bit single-cycle output
        call dsp_write
        mov ax, bx
        dec ax
        jmp .count

.dsp16: mov al, 41h                     ; Sound Blaster 16: sample rate
        call dsp_write
        mov al, [di+7]
        call dsp_write
        mov al, [di+6]
        call dsp_write
        mov al, [di+9]                  ; stereo bit (20h) in the mode byte
        shl al, 5
        cmp byte [di+8], 0
        jne .cmd16
        mov ah, al                      ; 8-bit: C0h, unsigned
        mov al, 0C0h
        call dsp_write
        mov al, ah
        call dsp_write
        mov ax, bx
        dec ax
        jmp .count
.cmd16: or al, 10h                      ; 16-bit: B0h, signed
        mov ah, al
        mov al, 0B0h
        call dsp_write
        mov al, ah
        call dsp_write
        mov ax, bx
        shr ax, 1
        dec ax
.count: push ax                         ; samples - 1, low byte first
        call dsp_write
        pop ax
        mov al, ah
        call dsp_write
.ret:   ret

; stops any sound and clears the DSP's interrupt status
sound_stop:
        push dx
        push ax
        mov al, 0D0h                    ; pause 8-bit DMA
        call dsp_write
        cmp byte [sb16], 0
        je .ack
        mov al, 0D5h                    ; pause 16-bit DMA
        call dsp_write
.ack:   mov dx, [sbport]
        add dx, 0Eh
        in al, dx                       ; 8-bit interrupt acknowledge
        cmp byte [sb16], 0
        je .done
        inc dx
        in al, dx                       ; 16-bit interrupt acknowledge
.done:  pop ax
        pop dx
        ret

sound_done:
        cmp byte [sound_ok], 0
        je .ret
        call sound_stop
        mov al, 0D3h                    ; speaker off
        call dsp_write
        mov byte [sound_ok], 0
.ret:   ret

; AUDREY /S: plays SCROLLUP.WAV (a short click) and waits for the DMA
; controller's terminal count, which proves the samples streamed out
sound_test:
        cmp byte [sound_ok], 0
        je .ret
        mov di, SND_PREV * 16 + sndtab
        cmp byte [di+11], 0
        je .ret
        mov dx, 08h                     ; status of the 8-bit DMA controller
        movzx cx, byte [sbdma]
        cmp byte [di+8], 0
        je .port
        mov dx, 0D0h                    ; or the 16-bit one
        movzx cx, byte [sbhdma]
        sub cx, 4
.port:  mov [tcport], dx
        mov al, 1
        shl al, cl
        mov [tcmask], al
        in al, dx                       ; reading clears old terminal counts
        call now
        mov [t0], eax
        mov ax, SND_PREV
        call play
.poll:  mov dx, [tcport]
        in al, dx
        test al, [tcmask]
        jnz .done
        call now
        sub eax, [t0]
        cmp eax, 55                     ; 3 seconds
        jb .poll
        mov dx, s_testfail
        call puts
        ret
.done:  mov dx, s_testok
        call puts
        call now
        sub eax, [t0]
        call dec16
        mov dx, s_ticks
        call puts
.ret:   ret

; AUDREY /S: what the sound setup found, one line each
sound_report:
        mov dx, s_sbat
        call puts
        mov ax, [sbport]
        call hex16
        mov dx, s_sbirq
        call puts
        movzx ax, byte [sbirq]
        call dec16
        mov dx, s_sbdma
        call puts
        movzx ax, byte [sbdma]
        call dec16
        mov dx, s_sbhdma
        call puts
        movzx ax, byte [sbhdma]
        call dec16
        mov dx, s_crlf
        call puts
        movzx bx, byte [sndstate]
        shl bx, 1
        mov dx, [sndstates+bx]
        call puts
        cmp byte [sndstate], 3
        jb .done
        mov dx, s_dspver
        call puts
        movzx ax, byte [dspmajor]
        call dec16
        mov dl, '.'
        call putc
        movzx ax, byte [dspminor]
        call dec16
        mov dx, s_mode16
        cmp byte [sb16], 0
        jne .mode
        mov dx, s_mode8
.mode:  call puts
        xor bx, bx
.each:  push bx
        mov si, bx
        shl si, 1
        mov dx, s_sound
        call puts
        mov si, [sndnames+si]
.name:  lodsb
        or al, al
        jz .named
        mov dl, al
        call putc
        jmp .name
.named: mov di, bx
        shl di, 4
        add di, sndtab
        cmp byte [di+11], 0
        jne .loaded
        mov dx, s_notloaded
        call puts
        jmp .nextsnd
.loaded:
        mov dx, s_colon
        call puts
        mov ax, [di+4]
        call dec16
        mov dx, s_bytes
        call puts
        mov ax, [di+6]
        call dec16
        mov dx, s_hz
        call puts
        mov dx, s_bits8
        cmp byte [di+8], 0
        je .bits
        mov dx, s_bits16
.bits:  call puts
        mov dx, s_mono
        cmp byte [di+9], 0
        je .chans
        mov dx, s_stereo
.chans: call puts
.nextsnd:
        pop bx
        inc bx
        cmp bx, NSOUNDS
        jb .each
.done:  ret

; ---------------------------------------------------------------- playlist

load_playlist:
        mov ax, 3D00h
        mov dx, s_slidestxt
        int 21h
        jnc .opened
        mov dx, s_noplaylist
        stc
        ret
.opened:
        mov bx, ax
        mov ah, 3Fh
        mov cx, TXTSIZE - 1
        mov dx, txtbuf
        int 21h
        pushf
        push ax
        mov ah, 3Eh
        int 21h
        pop ax
        popf
        jnc .read
        mov dx, s_noplaylist
        stc
        ret
.read:
        mov di, txtbuf
        add di, ax
        mov byte [di], 0
        mov word [count], 0
        mov word [line], 1
        mov si, txtbuf

.line_start:
        call skip_ws
        mov al, [si]
        or al, al
        jz .done
        cmp al, ';'
        je .skip_eol
        cmp al, 13
        je .skip_eol
        cmp al, 10
        je .skip_eol

        call get_token                  ; button name, IDLE or TOUCH
        cmp dword [tokbuf], 'TOUC'
        jne .not_touch
        cmp word [tokbuf+4], 'H'        ; 'H', 0
        jne .not_touch
        call skip_ws                    ; TOUCH 0 / TOUCH 1
        call get_number
        jnc .touch_ok
        mov dx, s_badtouch
        jmp .line_error
.touch_ok:
        or ax, ax
        setnz [touch_on]
        jmp .skip_eol
.not_touch:
        cmp dword [tokbuf], 'IDLE'
        jne .not_idle
        cmp byte [tokbuf+4], 0
        jne .not_idle
        call skip_ws                    ; IDLE seconds: after a visitor's
        call get_number                 ; last press, back home
        jnc .idle_ok
        mov dx, s_badidle
        jmp .line_error
.idle_ok:
        cmp ax, 10
        jae .idle_min
        mov ax, 10
.idle_min:
        cmp ax, 3600
        jbe .idle_max
        mov ax, 3600
.idle_max:
        mov bx, 182                     ; to timer ticks, as for SECONDS
        mul bx
        mov bx, 10
        div bx
        mov [holdticks], ax
        jmp .skip_eol
.not_idle:
        call match_chapter
        jnc .chapter_ok
        mov dx, s_badbutton
        jmp .line_error
.chapter_ok:
        mov [newchap], al
        call skip_ws
        call get_number                 ; seconds
        jnc .seconds_ok
        mov dx, s_badseconds
        jmp .line_error
.seconds_ok:
        cmp ax, 3600
        jbe .seconds_cap
        mov ax, 3600
.seconds_cap:
        or ax, ax
        jnz .seconds_min
        mov ax, 1
.seconds_min:
        mov bx, 182                     ; to timer ticks (18.2 per second)
        mul bx
        mov bx, 10
        div bx
        mov [newticks], ax
        call skip_ws
        call get_token                  ; file name
        or cx, cx
        jz .bad_name
        cmp cx, 12
        jbe .name_ok
.bad_name:
        mov dx, s_badname
        jmp .line_error
.name_ok:
        cmp word [count], MAXSLIDES
        jb .room
        mov dx, s_toomany
        jmp .line_error
.room:
        push si
        mov bx, [count]
        call entry_addr
        mov al, [newchap]
        mov [di], al
        mov ax, [newticks]
        mov [di+2], ax
        mov byte [di+STRIPNAME], 0
        add di, 4
        mov si, tokbuf
        mov cx, 13
        rep movsb
        pop si
        call skip_ws                    ; optional filmstrip file
        mov al, [si]
        cmp al, ' '
        jbe .stored
        cmp al, ';'
        je .stored
        call get_token
        cmp cx, 12
        jbe .strip_ok
        mov dx, s_badstrip
        jmp .line_error
.strip_ok:
        push si
        mov bx, [count]
        call entry_addr
        add di, STRIPNAME
        mov si, tokbuf
        mov cx, 13
        rep movsb
        pop si
.stored:
        inc word [count]

.skip_eol:
        mov al, [si]
        or al, al
        jz .done
        inc si
        cmp al, 10
        jne .skip_eol
        inc word [line]
        jmp .line_start

.done:
        cmp word [count], 0
        jne .have_slides
        mov dx, s_noslides
        stc
        ret
.have_slides:
        clc
        ret

.line_error:                            ; dx = reason
        push dx
        mov dx, s_lineprefix
        call puts
        mov ax, [line]
        call dec16
        mov dx, s_colon
        call puts
        pop dx
        call puts
        mov dx, s_crlf
        stc
        ret

skip_ws:
        cmp byte [si], ' '
        je .skip
        cmp byte [si], 9
        jne .done
.skip:  inc si
        jmp skip_ws
.done:  ret

; copies the next word at si, upper-cased, to tokbuf; cx = its full length
get_token:
        mov di, tokbuf
        xor cx, cx
.next:  mov al, [si]
        cmp al, ' '
        jbe .end
        cmp al, ';'
        je .end
        cmp al, 'a'
        jb .store
        cmp al, 'z'
        ja .store
        sub al, 20h
.store: cmp cx, 15
        jae .skip
        mov [di], al
        inc di
.skip:  inc cx
        inc si
        jmp .next
.end:   mov byte [di], 0
        ret

; ax = decimal number at si (at most 9999); CF if there is none
get_number:
        xor ax, ax
        xor cx, cx
.next:  mov bl, [si]
        cmp bl, '0'
        jb .end
        cmp bl, '9'
        ja .end
        cmp ax, 999
        ja .big
        mov dx, 10
        mul dx
        sub bl, '0'
        xor bh, bh
        add ax, bx
.big:   inc cx
        inc si
        jmp .next
.end:   cmp cx, 1
        ret                             ; CF set when cx = 0

; al = chapter 0..5 for the word in tokbuf; CF if unknown
match_chapter:
        push si
        mov bx, chapters
        xor dl, dl
.try:   mov si, tokbuf
        mov di, bx
.cmp:   mov al, [si]
        cmp al, [di]
        jne .differ
        or al, al
        jz .found
        inc si
        inc di
        jmp .cmp
.differ:
        mov di, bx                      ; skip to the next keyword
.skipkw:
        cmp byte [di], 0
        je .nextkw
        inc di
        jmp .skipkw
.nextkw:
        inc di
        mov bx, di
        inc dl
        cmp byte [bx], 0FFh
        jne .try
        pop si
        stc
        ret
.found: movzx bx, dl
        mov al, [chapnum+bx]            ; aliases share a chapter
        pop si
        clc
        ret

; di = address of entry bx
entry_addr:
        push ax
        push dx
        mov ax, bx
        mov dx, ENTRY
        mul dx
        add ax, entries
        mov di, ax
        pop dx
        pop ax
        ret

; bx = first slide with chapter al; CF if none
find_chapter:
        xor bx, bx
.next:  cmp bx, [count]
        jae .none
        call entry_addr
        cmp [di], al
        je .found
        inc bx
        jmp .next
.none:  stc
        ret
.found: clc
        ret

next_index:
        mov ax, [cur]
        inc ax
        cmp ax, [count]
        jb .ok
        xor ax, ax
.ok:    mov [cur], ax
        ret

prev_index:
        mov ax, [cur]
        or ax, ax
        jnz .dec
        mov ax, [count]
.dec:   dec ax
        mov [cur], ax
        ret

; the touchscreen, through the DOS mouse driver (TOUCH + CTMOUSE at boot):
; on if INT 33h answers and SLIDES.TXT does not say TOUCH 0
touch_init:
        mov byte [touch_ok], 0
        cmp byte [touch_on], 0
        je .ret
        push es
        xor ax, ax
        mov es, ax
        mov ax, [es:33h*4]
        or ax, [es:33h*4+2]
        pop es
        jz .ret                         ; no INT 33h handler
        xor ax, ax                      ; reset: AX = FFFFh if a driver is there
        int 33h
        cmp ax, 0FFFFh
        jne .ret
        mov byte [touch_ok], 1
        mov byte [touch_was], 0
.ret:   ret

; CF on a new tap (a button that was up and is now down)
poll_touch:
        cmp byte [touch_ok], 0
        je .none
        mov ax, 3
        int 33h
        and bl, 7
        mov al, [touch_was]
        mov [touch_was], bl
        not al
        and al, bl
        jz .none
        stc
        ret
.none:  clc
        ret

; [cur] = the HOME slide, or the first slide if none is marked HOME
home_index:
        mov al, HOME
        call find_chapter
        jnc .found
        xor bx, bx
.found: mov [cur], bx
        ret

; the knob: moves [cur] to the next (ax = 1) or previous (ax = -1) CHANNEL
; slide, wrapping around; with no CHANNEL slides, to the next/previous slide
step_channel:
        mov cx, [count]
        mov bx, [cur]
.try:   add bx, ax
        cmp bx, 0
        jge .not_neg
        mov bx, [count]
        dec bx
.not_neg:
        cmp bx, [count]
        jb .in_range
        xor bx, bx
.in_range:
        call entry_addr
        cmp byte [di], CHANNEL
        je .found
        loop .try
        cmp ax, 1                       ; no channels at all
        je next_index
        jmp prev_index
.found: mov [cur], bx
        ret

; CF if a knob event comes too soon after the last one (one detent sends
; several arrow keys)
nav_allowed:
        call now
        mov ebx, eax
        sub ebx, [navtick]
        cmp ebx, NAVGAP
        jb .too_soon
        mov [navtick], eax
        clc
        ret
.too_soon:
        stc
        ret

; ---------------------------------------------------------------- video

init_video:
        mov ax, 4F01h
        mov cx, MODE
        mov di, modeinfo
        int 10h
        cmp ax, 004Fh
        jne .fail
        test word [modeinfo], 1
        jz .fail
        cmp word [modeinfo+18], 640
        jne .fail
        cmp word [modeinfo+20], 480
        jne .fail
        cmp byte [modeinfo+25], 16
        jne .fail
        mov ax, [modeinfo+16]
        mov [pitch], ax
        mov ax, [modeinfo+8]
        or ax, ax
        jnz .seg_ok
        mov ax, 0A000h
.seg_ok:
        mov [winseg], ax
        mov bx, [modeinfo+4]            ; window granularity in KiB
        or bx, bx
        jnz .gran_ok
        mov bx, 64
.gran_ok:
        mov ax, 64
        xor dx, dx
        div bx
        or ax, ax
        jnz .steps_ok
        mov ax, 1
.steps_ok:
        mov [steps], ax
        clc
        ret
.fail:  mov dx, s_novideo
        stc
        ret

set_gfx:
        mov ax, 4F02h
        mov bx, MODE
        int 10h
        mov word [curbank], 0FFFFh
        cmp ax, 004Fh
        je .ok
        mov ax, 0003h
        int 10h
        mov dx, s_novideo
        stc
        ret
.ok:    clc
        ret

; ax = 64 KiB window number
set_bank:
        cmp ax, [curbank]
        je .same
        push ax
        push bx
        push cx
        push dx
        mov [curbank], ax
        mul word [steps]
        mov dx, ax
        mov ax, 4F05h
        xor bx, bx
        int 10h
        pop dx
        pop cx
        pop bx
        pop ax
.same:  ret

; ---------------------------------------------------------------- slides

; shows the BMP named at dx; CF with dx = reason on failure
show_file:
        mov [curname], dx
        mov ax, 3D00h
        int 21h
        jnc .open
        mov dx, s_nofile
        stc
        ret
.open:  mov [handle], ax
        mov bx, ax
        mov ah, 3Fh
        mov cx, 54
        mov dx, bmphdr
        int 21h
        jc .short
        cmp ax, 54
        jb .short
        cmp word [bmphdr], 'BM'
        jne .notbmp
        cmp dword [bmphdr+18], 640
        jne .badsize
        mov byte [topdown], 0
        cmp dword [bmphdr+22], 480
        je .height_ok
        cmp dword [bmphdr+22], -480
        jne .badsize
        mov byte [topdown], 1
.height_ok:
        cmp dword [bmphdr+30], 0
        jne .notbmp
        mov word [chunkbytes], CHUNKROWS * 1920
        mov byte [bpp8], 0
        cmp word [bmphdr+28], 24
        je .seek
        cmp word [bmphdr+28], 8
        jne .notbmp
        call load_palette
        jc .short
        mov word [chunkbytes], CHUNKROWS * 640
        mov byte [bpp8], 1
.seek:  mov ax, 4200h                   ; seek to the pixels
        mov bx, [handle]
        mov dx, [bmphdr+10]
        mov cx, [bmphdr+12]
        int 21h
        jc .short

        xor bp, bp                      ; rows done
.chunk:
        mov ah, 3Fh
        mov bx, [handle]
        mov cx, [chunkbytes]
        mov dx, rowbuf
        int 21h
        jc .short
        cmp ax, [chunkbytes]
        jb .short
        mov si, rowbuf
        mov cx, CHUNKROWS
.row:   push cx
        mov ax, bp                      ; file row -> screen row
        cmp byte [topdown], 0
        jne .y_ok
        mov ax, 479
        sub ax, bp
.y_ok:  call draw_row
        pop cx
        inc bp
        loop .row
        cmp bp, 480
        jb .chunk

        mov ah, 3Eh
        mov bx, [handle]
        int 21h
        clc
        ret

.short:  mov dx, s_short
         jmp .fail
.notbmp: mov dx, s_notbmp
         jmp .fail
.badsize:
        mov dx, s_badsize
.fail:  push dx
        mov ah, 3Eh
        mov bx, [handle]
        int 21h
        pop dx
        stc
        ret

; 8-bit BMP: reads the palette (after the info header) into pal565 as
; 16-bit colors; CF if it cannot be read
load_palette:
        mov ecx, [bmphdr+46]            ; colors used; 0 means 256
        or ecx, ecx
        jz .all
        cmp ecx, 256
        jbe .count_ok
.all:   mov ecx, 256
.count_ok:
        mov [palcount], cx
        mov eax, [bmphdr+14]            ; info header size
        add eax, 14
        mov dx, ax
        shr eax, 16
        mov cx, ax
        mov ax, 4200h
        mov bx, [handle]
        int 21h
        jc .fail
        mov cx, [palcount]
        shl cx, 2
        mov ah, 3Fh
        mov bx, [handle]
        mov dx, rowbuf
        int 21h
        jc .fail
        mov cx, [palcount]
        shl cx, 2
        cmp ax, cx
        jb .fail
        mov si, rowbuf
        mov di, pal565
        mov cx, 256                     ; unused entries stay black
.entry: xor ax, ax
        cmp cx, 256
        ja .store
        mov bx, 256
        sub bx, cx
        cmp bx, [palcount]
        jae .store
        movzx ax, byte [si+2]           ; red
        and al, 0F8h
        shl ax, 8
        movzx dx, byte [si+1]           ; green
        and dl, 0FCh
        shl dx, 3
        or ax, dx
        movzx dx, byte [si]             ; blue
        shr dx, 3
        or ax, dx
        add si, 4
.store: mov [di], ax
        add di, 2
        loop .entry
        clc
        ret
.fail:  stc
        ret

; draws one row from si on screen row ax (640 BGR pixels, or 640 palette
; indexes for an 8-bit BMP); si advances past them
draw_row:
        movzx eax, ax
        movzx edx, word [pitch]
        imul eax, edx
        mov di, ax
        shr eax, 16
        call set_bank
        mov es, [winseg]
        mov cx, 640
        cmp byte [bpp8], 0
        jne .index
.pixel: mov bl, [si]                    ; blue
        mov bh, [si+1]                  ; green
        mov dl, [si+2]                  ; red
        add si, 3
        movzx ax, dl
        and al, 0F8h
        shl ax, 8
        movzx dx, bh
        and dl, 0FCh
        shl dx, 3
        or ax, dx
        movzx dx, bl
        shr dx, 3
        or ax, dx
        stosw
        or di, di
        jnz .same_bank
        mov ax, [curbank]               ; crossed into the next window
        inc ax
        call set_bank
.same_bank:
        loop .pixel
        push ds
        pop es
        ret

.index: movzx bx, byte [si]             ; 8-bit: palette lookup
        inc si
        add bx, bx
        mov ax, [pal565+bx]
        stosw
        or di, di
        jnz .same_bank8
        mov ax, [curbank]
        inc ax
        call set_bank
.same_bank8:
        loop .index
        push ds
        pop es
        ret

; text-mode message about the current slide, shown for 5 seconds
show_error:
        push dx
        mov ax, 0003h
        int 10h
        mov dx, s_errhead
        call puts
        mov si, [curname]
.name:  lodsb
        or al, al
        jz .named
        mov dl, al
        call putc
        jmp .name
.named: mov dx, s_colon
        call puts
        pop dx
        call puts
        mov dx, s_errtail
        call puts
        call now
        add eax, 91
        mov ebx, eax
.wait:  sti
        hlt
        call now
        cmp eax, ebx
        jb .wait
        ret

; ---------------------------------------------------------------- helpers

now:    push ds
        push word 40h
        pop ds
        mov eax, [6Ch]
        pop ds
        ret

flush_keys:
        mov ah, 01h
        int 16h
        jz .done
        mov ah, 00h
        int 16h
        jmp flush_keys
.done:  ret

puts:   mov ah, 09h
        int 21h
        ret

putc:   mov ah, 02h
        int 21h
        ret

hex16:  push cx
        mov cx, 4
.h:     rol ax, 4
        push ax
        and al, 0Fh
        add al, '0'
        cmp al, '9'
        jbe .d
        add al, 7
.d:     mov dl, al
        call putc
        pop ax
        loop .h
        pop cx
        ret

dec16:  push bx
        push cx
        mov bx, 10
        xor cx, cx
.div:   xor dx, dx
        div bx
        push dx
        inc cx
        or ax, ax
        jnz .div
.out:   pop dx
        add dl, '0'
        call putc
        loop .out
        pop cx
        pop bx
        ret

; ---------------------------------------------------------------- data

chapters    db '-', 0, 'MAIL', 0, 'BROWSER', 0, 'ADDRESS', 0
            db 'CALENDAR', 0, 'SETUP', 0, 'DATEBOOK', 0, 'ACTIONS', 0
            db 'CHANNEL', 0, 'HOME', 0, 0FFh
chapnum     db 0, 1, 2, 3, 4, 5, 4, 5, CHANNEL, HOME

s_slidestxt db 'SLIDES.TXT', 0
s_noplaylist db 'Audrey exhibit: cannot read SLIDES.TXT on this card.', 13, 10, '$'
s_noslides  db 'Audrey exhibit: SLIDES.TXT lists no slides.', 13, 10, '$'
s_lineprefix db 'Audrey exhibit: SLIDES.TXT line $'
s_badbutton db 'the first word must be MAIL, BROWSER, ADDRESS, DATEBOOK, ACTIONS, CHANNEL, HOME or -$'
s_badseconds db 'the second word must be a number of seconds$'
s_badname   db 'the third word must be a file name like MAIL.BMP$'
s_badstrip  db 'the fourth word must be a file name like CH1S.BMP$'
s_badidle   db 'IDLE must be followed by a number of seconds$'
s_badtouch  db 'TOUCH must be followed by 1 (taps on the screen wake Audrey) or 0$'
s_toomany   db 'too many slides (64 at most)$'
s_novideo   db 'Audrey exhibit: no 640x480 16-bit VESA mode 0111h.', 13, 10, '$'
s_errhead   db 13, 10, ' Audrey exhibit: cannot show slide $'
s_errtail   db 13, 10, 13, 10
            db ' Check SLIDES.TXT and the file on the card (640x480, 8- or 24-bit BMP).', 13, 10
            db ' Moving on to the next slide in 5 seconds.', 13, 10, '$'
s_nofile    db 'file not found$'
s_short     db 'file is too short or unreadable$'
s_notbmp    db 'not an uncompressed 8-bit or 24-bit BMP$'
s_badsize   db 'not 640x480 pixels$'
s_quit      db 'Audrey exhibit stopped (Esc). Type AUDREY to start it again.', 13, 10, '$'
s_colon     db ': $'
s_crlf      db 13, 10, '$'

s_blasterenv db 'BLASTER=', 0
sndnames    dw n_wake, n_menu, n_next, n_prev
n_wake      db 'WAKEUP.WAV', 0
n_menu      db 'MENUOPEN.WAV', 0
n_next      db 'SCROLLDN.WAV', 0
n_prev      db 'SCROLLUP.WAV', 0
s_sbat      db 'Sound Blaster (BLASTER or default): port $'
s_sbirq     db 'h, IRQ $'
s_sbdma     db ', DMA $'
s_sbhdma    db ', 16-bit DMA $'
s_mode16    db ' (Sound Blaster 16: 8/16-bit, mono/stereo)', 13, 10, '$'
s_mode8     db ' (older Sound Blaster: 8-bit mono only)', 13, 10, '$'
s_hz        db '$'
s_testok    db 'Sound test: SCROLLUP.WAV streamed out by DMA; finished after $'
s_ticks     db ' timer ticks (18.2 a second)', 13, 10, '$'
s_testfail  db 'Sound test: the DMA transfer did not finish within 3 seconds (probably silent)', 13, 10, '$'
tcport      dw 0
tcmask      db 0
t0          dd 0
s_bits8     db ' Hz, 8-bit$'
s_bits16    db ' Hz, 16-bit$'
s_mono      db ' mono', 13, 10, '$'
s_stereo    db ' stereo', 13, 10, '$'
sndstates   dw s_st0, s_st1, s_st2, s_st3, s_st4
s_st0       db 'Sound: not set up', 13, 10, '$'
s_st1       db 'Sound: off, the DMA channel is not 0-3', 13, 10, '$'
s_st2       db 'Sound: off, no Sound Blaster DSP answered', 13, 10, '$'
s_st3       db 'Sound: off, no memory for the sounds', 13, 10, '$'
s_st4       db 'Sound: ready', 13, 10, '$'
s_dspver    db 'DSP version $'
s_sound     db '  $'
s_notloaded db ': not loaded (missing, or not an 8-bit mono PCM WAV)', 13, 10, '$'
s_bytes     db ' bytes, $'
pagetab     db 87h, 83h, 81h, 82h
pagetab16   db 0, 8Bh, 89h, 8Ah         ; DMA 5, 6, 7
sbport      dw 220h
sbirq       db 7
sbdma       db 1
sbhdma      db 5
sb16        db 0
sound_ok    db 0
sndstate    db 0
diag        db 0
dspmajor    db 0
dspminor    db 0
gotfmt      db 0
shandle     dw 0
clen        dd 0
sndnext     dd 0
sndend      dd 0
sndtab      times NSOUNDS * 16 db 0

count       dw 0
cur         dw 0
line        dw 1
held        db 0
holdticks   dw HOLDTICKS            ; IDLE in SLIDES.TXT changes it
touch_on    db 1                    ; TOUCH 0 in SLIDES.TXT turns taps off
touch_ok    db 0
touch_was   db 0
phase       db 0                    ; 1 while the filmstrip is up
stripdone   db 0
bpp8        db 0
chunkbytes  dw 0
palcount    dw 0
topdown     db 0
newchap     db 0
newticks    dw 0
curname     dw 0
handle      dw 0
pitch       dw 1280
winseg      dw 0A000h
steps       dw 1
curbank     dw 0FFFFh
last        dd 0
deadline    dd 0
navtick     dd 0

TXTSIZE     equ 4096

section .bss
wavhdr      resb 12
wavfmt      resb 16
tokbuf      resb 16
bmphdr      resb 54
modeinfo    resb 256
pal565      resw 256
entries     resb MAXSLIDES * ENTRY
txtbuf      resb TXTSIZE
rowbuf      resb CHUNKROWS * ROWBYTES
