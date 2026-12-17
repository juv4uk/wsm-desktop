{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Усі форми вбудованого асемблера Кісточки в одному місці: сам виконуватися
  не мусить, лише збиратися й дизасемблюватися (tests/asm_forms.sh).
}
{$mode objfpc}{$H-}
{$asmmode intel}
program asm_forms;

var
  Count: LongInt;
  Small: Byte;
  Wide: Int64;
  Half: Word;

procedure Raw; assembler; nostackframe;
asm
  cli
  sti
  cld
  pause
  cpuid
  xgetbv
  rdtsc
  rdtscp
  mov rax, rcx
  mov r8, r15
  mov eax, 305419896
  mov r9d, ebx
  mov cx, 4660
  mov r10w, dx
  mov al, 66
  mov sil, dil
  mov r12b, 1
  mov rsp, rbp
  mov rax, 1311768467294899695
  in al, dx
  in ax, dx
  in eax, dx
  in al, 96
  out dx, al
  out dx, ax
  out dx, eax
  out 128, eax
  out 129, ax
  out 130, al
  xor ecx, ecx
  xor al, al
  xor r8, r8
  jmp @done
  hlt
@done:
  jmp @done
  ret
  iretq
end;

begin
  Count := 7; Small := 1; Wide := 2; Half := 3;
  asm
    mov eax, Count
    mov Count, ecx
    mov al, Small
    mov Small, r9b
    mov rax, Wide
    mov Wide, r8
    mov Half, dx
    hlt
  end;
end.
