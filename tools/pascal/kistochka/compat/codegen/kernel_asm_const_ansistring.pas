{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ `const S: AnsiString` в асемблерній підпрограмі (`assembler; nostackframe`).

  Стіна збірки ядра: `kernel/src/wsm.rtlboot.pas:53` -

      function NoBasicEvent(EventAttributes: Pointer; AManualReset,
        InitialState: Boolean; const Name: AnsiString): PEventState;
        assembler; nostackframe;

  FPC 3.2.2 приймає такий заголовок: `const AnsiString` - це вказівник на
  дані рядка в тому самому регістрі System V (тут rcx, четвертий), а не
  копія. Кісточка відмовляла `ceUnsupported` на перевірці параметрів
  асемблерної підпрограми: там дозволені лише скаляри, переліки й
  вказівники, а `dkAnsiStr` до списку не входив.

  Що перевіряється:

  - `const S: AnsiString` (і `AnsiString` за значенням) в асемблерній
    підпрограмі приймається; вказівник приходить у регістрі System V;
  - довжина рядка лежить за вказівником у `[reg - 8]`, як у FPC;
  - кілька параметрів перед ним (Pointer, Boolean, Boolean) не зсувають
    його з четвертого регістра;
  - процедура з таким параметром теж приймається.

  Межа: тіло - лише профіль, який Кісточка кодує (двоперандні `mov` із
  пам'яттю, безоперандний `ret`); імена параметрів в асемблері - регістри,
  тож у тілі їх не видно.

  Порівнюється весь stdout побайтово й код виходу; FPC і Кісточка мусять дати
  те саме. }
{$mode fpc}{$CODEPAGE UTF8}{$H+}{$asmmode intel}
program kernel_asm_const_ansistring;

{ Довжина AnsiString-параметра: заголовок лежить перед даними. }
function LenOf(const S: AnsiString): LongInt; assembler; nostackframe;
asm
  mov rax, qword ptr [rdi - 8]
end;

{ Заголовок із wsm.rtlboot.pas:53: четвертий параметр - const AnsiString. }
function NoBasicEvent(EventAttributes: Pointer; AManualReset, InitialState: Boolean;
  const Name: AnsiString): LongInt; assembler; nostackframe;
asm
  mov rax, 1
end;

procedure Ignore(const S: AnsiString); assembler; nostackframe;
asm
  mov rax, 7
end;

var
  S: AnsiString;
begin
  S := 'hello';
  WriteLn(LenOf(S));
  WriteLn(LenOf('abcd'));
  WriteLn(NoBasicEvent(nil, True, False, 'x'));
  Ignore(S);
  WriteLn('done');
end.
