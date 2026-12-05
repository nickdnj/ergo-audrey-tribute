; VESAINFO.COM -- list VESA (VBE) video modes, then draw a 5-second test
; pattern in the first 640x480 16-bit mode using banked writes at A000h,
; the same real-mode method the kiosk app will use.
; Output goes to stdout, so run it as: VESAINFO >> D:\PROBE.LOG
; Build: nasm -f bin -o VESAINFO.COM VESAINFO.ASM

        bits 16
        cpu 386
        org 100h

start:
        cld
        mov dword [vbeinfo], 'VBE2'
        mov ax, 4F00h
        mov di, vbeinfo
        int 10h
        cmp ax, 004Fh
        je .have_vbe
        mov dx, s_novbe
        call puts
        jmp exit

.have_vbe:
        mov dx, s_vbe
        call puts
        mov ax, [vbeinfo+4]             ; version, BCD (0300h = 3.0)
        call hex16
        mov dx, s_mem
        call puts
        mov ax, [vbeinfo+18]            ; memory in 64 KiB blocks
        shl ax, 6                       ; to KiB
        call dec16
        mov dx, s_kib
        call puts

        lfs si, [vbeinfo+14]            ; far pointer to the mode list
.next_mode:
        mov bp, [fs:si]
        cmp bp, 0FFFFh
        je .list_done
        add si, 2
        push fs
        push si
        mov ax, 4F01h
        mov cx, bp
        mov di, modeinfo
        int 10h
        pop si
        pop fs
        cmp ax, 004Fh
        jne .next_mode

        mov dx, s_mode
        call puts
        mov ax, bp
        call hex16
        mov dl, ' '
        call putc
        mov ax, [modeinfo+18]
        call dec16
        mov dl, 'x'
        call putc
        mov ax, [modeinfo+20]
        call dec16
        mov dl, 'x'
        call putc
        movzx ax, byte [modeinfo+25]
        call dec16
        mov dx, s_attr
        call puts
        mov ax, [modeinfo]
        call hex16
        mov dx, s_model
        call puts
        movzx ax, byte [modeinfo+27]
        call dec16
        mov dx, s_pitch
        call puts
        mov ax, [modeinfo+16]
        call dec16
        mov dx, s_gran
        call puts
        mov ax, [modeinfo+4]
        call dec16
        mov dx, s_win
        call puts
        mov ax, [modeinfo+8]
        call hex16
        mov dx, s_lfb
        call puts
        mov eax, [modeinfo+40]
        call hex32
        call crlf

        ; remember the first 640x480 mode with 16 bits per pixel
        cmp word [target], 0
        jne .next_mode
        cmp word [modeinfo+18], 640
        jne .next_mode
        cmp word [modeinfo+20], 480
        jne .next_mode
        cmp byte [modeinfo+25], 16
        jne .next_mode
        test word [modeinfo], 1         ; supported by this hardware
        jz .next_mode
        mov [target], bp
        mov ax, [modeinfo+16]
        mov [pitch], ax
        mov ax, [modeinfo+4]
        mov [gran], ax
        mov ax, [modeinfo+8]
        mov [winseg], ax
        jmp .next_mode

.list_done:
        cmp word [target], 0
        jne .draw
        mov dx, s_notarget
        call puts
        jmp exit

.draw:
        mov dx, s_drawing
        call puts
        mov ax, [target]
        call hex16
        call crlf
        mov ah, 68h                     ; commit the log before the mode change
        mov bx, 1
        int 21h

        mov ax, [gran]                  ; bank steps per 64 KiB window
        or ax, ax
        jnz .g_ok
        mov ax, 64
.g_ok:
        mov bx, ax
        mov ax, 64
        xor dx, dx
        div bx
        or ax, ax
        jnz .s_ok
        mov ax, 1
.s_ok:
        mov [steps], ax

        mov ax, 4F02h
        mov bx, [target]
        int 10h
        cmp ax, 004Fh
        je .set_ok
        mov ax, 0003h
        int 10h
        mov dx, s_setfail
        call puts
        jmp exit

.set_ok:
        mov word [curbank], 0FFFFh
        mov es, [winseg]
        xor cx, cx                      ; y
.row:
        xor bx, bx                      ; x
.pixel:
        call color                      ; ax = RGB565 for (bx, cx)
        push ax
        movzx eax, cx
        movzx edx, word [pitch]
        imul eax, edx
        movzx edx, bx
        shl edx, 1
        add eax, edx                    ; byte offset in video memory
        mov di, ax                      ; offset within the 64 KiB window
        shr eax, 16                     ; 64 KiB window number
        cmp ax, [curbank]
        je .same_bank
        mov [curbank], ax
        push bx
        push cx
        mul word [steps]
        mov dx, ax
        mov ax, 4F05h
        xor bx, bx
        int 10h
        pop cx
        pop bx
.same_bank:
        pop ax
        mov [es:di], ax
        inc bx
        cmp bx, 640
        jb .pixel
        inc cx
        cmp cx, 480
        jb .row

        push ds                         ; wait about 5 seconds (91 ticks)
        mov ax, 40h
        mov ds, ax
        mov ebx, [6Ch]
        add ebx, 91
.wait:
        cmp [6Ch], ebx
        jb .wait
        pop ds

        mov ax, 0003h
        int 10h
        mov dx, s_drawn
        call puts

exit:
        mov ax, 4C00h
        int 21h

; color: bx = x, cx = y, returns ax = RGB565
color:
        push bx
        push dx
        cmp cx, 240
        jae .ramps
        mov ax, bx                      ; top half: eight color bars
        mov dl, 80
        div dl                          ; al = bar
        movzx bx, al
        shl bx, 1
        mov ax, [bars+bx]
        jmp .done
.ramps:
        mov ax, cx                      ; bottom half: four ramps
        sub ax, 240
        mov dl, 60
        div dl
        mov dl, al                      ; dl = band 0..3
        mov ax, bx
        push dx
        xor dx, dx
        push bx
        mov bx, 20
        div bx                          ; ax = 0..31
        pop bx
        pop dx
        mov dh, al                      ; dh = 5-bit level
        mov ax, bx
        push dx
        xor dx, dx
        push bx
        mov bx, 10
        div bx                          ; ax = 0..63
        pop bx
        pop dx
        mov bx, ax                      ; bx = 6-bit level
        movzx ax, dh
        cmp dl, 0
        jne .not_red
        shl ax, 11
        jmp .done
.not_red:
        cmp dl, 1
        jne .not_green
        mov ax, bx
        shl ax, 5
        jmp .done
.not_green:
        cmp dl, 2
        je .done                        ; blue: ax already the 5-bit level
        shl bx, 5                       ; gray
        or bx, ax
        shl ax, 11
        or ax, bx
.done:
        pop dx
        pop bx
        ret

puts:   mov ah, 09h
        int 21h
        ret

putc:   mov ah, 02h
        int 21h
        ret

crlf:   mov dx, s_crlf
        jmp puts

hex32:  push eax
        shr eax, 16
        call hex16
        pop eax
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

bars:   dw 0FFFFh, 0FFE0h, 07FFh, 07E0h, 0F81Fh, 0F800h, 001Fh, 0000h

s_novbe     db 'VESAINFO: no VBE BIOS', 13, 10, '$'
s_vbe       db 'VESAINFO: VBE version $'
s_mem       db ', video memory $'
s_kib       db ' KiB', 13, 10, '$'
s_mode      db 'mode $'
s_attr      db ' attr $'
s_model     db ' model $'
s_pitch     db ' pitch $'
s_gran      db ' gran $'
s_win       db ' winA $'
s_lfb       db ' lfb $'
s_notarget  db 'VESAINFO: no usable 640x480 16-bit mode', 13, 10, '$'
s_drawing   db 'VESAINFO: drawing test pattern in mode $'
s_setfail   db 'VESAINFO: mode set failed', 13, 10, '$'
s_drawn     db 'VESAINFO: test pattern shown for 5 seconds', 13, 10, '$'
s_crlf      db 13, 10, '$'

target      dw 0
pitch       dw 0
gran        dw 0
winseg      dw 0A000h
steps       dw 1
curbank     dw 0

vbeinfo     times 512 db 0
modeinfo    times 256 db 0
