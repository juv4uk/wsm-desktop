{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Усі форми вбудованого асемблера Кісточки в одному місці: сам виконуватися
  не мусить, лише збиратися й дизасемблюватися (tests/asm_forms.sh).
}
{$mode fpc}{$CODEPAGE UTF8}{$H-}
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
  wbinvd
end;

{ Друга група: арифметика, стек, переходи, адреси. Байти йдуть одразу за Raw. }
procedure More; assembler; nostackframe;
asm
  add eax, ebx
  add rcx, 1
  sub rsp, 8
  and rsp, -16
  or al, 3
  cmp r9d, 300
  cmp al, bl
  test eax, eax
  test r10b, r10b
  inc ecx
  dec r11
  not rax
  neg r8d
  push rbx
  push r12
  push r15
  pop r15
  pop r13
  pop rax
  pushfq
  popfq
  movzx eax, dil
  movzx rax, cx
  jz @a
  jne @a
  jae @a
  jl @a
@a:
  lea rax, [rip + Raw]
  lea rdx, [Count]
  lidt [rax]
  call Raw
  jmp Raw
  ret
end;

{ Третя група: пам'ять [reg+зсув], [reg+reg*k], [rip+Змінна]. Байти йдуть за More. }
procedure Mem; assembler; nostackframe;
asm
  mov rsi, qword ptr [rsp]
  mov edx, dword ptr [rip + Count]
  mov dword ptr [rip + Count], ecx
  mov dword ptr [rdx + rbx*4], eax
  mov eax, dword ptr [rbx + rdx*4]
  mov dword ptr [rdi], eax
  inc qword ptr [rip + Count]
  lea rbx, [rip + Count]
  mov al, byte ptr [rbp]
  mov r10, qword ptr [r13 + 8]
  mov word ptr [r12 + 300], dx
  add eax, dword ptr [rsp + 16]
  cmp qword ptr [r9], -1
  mov byte ptr [rdi + 1], 7
  mov dword ptr [rdi], 100000
  movzx eax, byte ptr [rsi]
  lidt [rsp]
  ret
end;

{ Четверта група: MSR і VMX без операндів (модуль гіпервізора). }
procedure Ring0; assembler; nostackframe;
asm
  rdmsr
  wrmsr
  vmlaunch
  vmresume
  vmxoff
  sgdt [rdi]
  sidt [rdi]
  ltr ax
  seta al
  vmxon qword ptr [rdi]
  vmclear qword ptr [rdi]
  vmptrld qword ptr [rdi]
  db $0F, $79, $FE
  lea rdx, [rip + @done]
  hlt
@done:
  ret
end;

{ П'ята група: керуючі регістри - читання й запис (0F 20 /r і 0F 22 /r). }
procedure Control; assembler; nostackframe;
asm
  mov rax, cr0
  mov cr0, rdi
  mov cr4, rdi
  mov cr3, rsi
  mov r8, cr4
  ret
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
