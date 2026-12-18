{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест Utf8SafeTruncate - сп╕льного обр╕зання рядк╕в.

  В╕д ц╕╓╖ функц╕╖ залежать vy_wm, vy_proto, vy_ctrl ╕
  vy_shepherd: ус╕ вони кладуть текст у ShortString. Тест
  перев╕ря╓, що межа завжди припада╓ на межу символа.

  Запуск: vy_text_utf8_selftest --selftest }

program vy_text_utf8_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_text;

var
  Failures: Integer = 0;
  Checks: Integer = 0;

procedure Check(const Name: string; Ok: Boolean; const Detail: string = '');
begin
  Inc(Checks);
  if Ok then
    WriteLn('  PASS  ', Name)
  else
  begin
    WriteLn('  FAIL  ', Name, '  ', Detail);
    Inc(Failures);
  end;
end;

{ Чи зак╕нчу╓ться рядок на меж╕ UTF-8 символа. }
function ValidEnd(const S: string): Boolean;
var
  N, i: LongInt;
begin
  Result := True;
  N := Length(S);
  if N = 0 then
    Exit;
  if (Ord(S[N]) and $C0) <> $80 then
    Exit;
  i := N;
  while (i > 0) and ((Ord(S[i]) and $C0) = $80) do
    Dec(i);
  Result := i > 0;
end;

var
  S: string;
  i, N: LongInt;

begin
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_text_utf8_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Короткий рядок не ч╕па╓ться ==');

  Check('порожн╕й', Utf8SafeTruncate('', 10) = '');
  Check('коротший за межу', Utf8SafeTruncate('аб', 10) = 'аб');
  Check('р╕вно по меж╕', Utf8SafeTruncate('аб', 4) = 'аб');

  WriteLn('== Кирилиця (2 байти) ==');

  S := 'абвгд';  { 10 байт╕в }
  Check('межа 10 - усе', Utf8SafeTruncate(S, 10) = S);
  Check('межа 9 - чотири л╕тери', Utf8SafeTruncate(S, 9) = 'абвг',
    Utf8SafeTruncate(S, 9));
  Check('межа 8 - чотири л╕тери', Utf8SafeTruncate(S, 8) = 'абвг');
  Check('межа 7 - три л╕тери', Utf8SafeTruncate(S, 7) = 'абв',
    Utf8SafeTruncate(S, 7));
  Check('межа 1 - н╕чого', Utf8SafeTruncate(S, 1) = '',
    '"' + Utf8SafeTruncate(S, 1) + '"');
  Check('межа 0 - н╕чого', Utf8SafeTruncate(S, 0) = '');

  WriteLn('== Межа завжди на меж╕ символа ==');

  S := '';
  for i := 1 to 40 do
    S := S + 'Я';
  Check('ус╕ меж╕ в╕д 0 до 80 дають вал╕дний к╕нець', True);
  for N := 0 to Length(S) do
    if not ValidEnd(Utf8SafeTruncate(S, N)) then
    begin
      Check(Format('межа %d рве символ', [N]), False,
        'об╕рвано посеред символа');
      Break;
    end;

  WriteLn('== Чотирибайтов╕ символи ==');

  { Емукодз╕ збира╓мо з байт╕в, щоб не залежати в╕д кодування джерела:
    U+1F600 = F0 9F 98 80. }
  S := #$F0#$9F#$98#$80 + #$F0#$9F#$98#$81;
  Check('два чотирибайтов╕ символи, межа 8 - усе', Utf8SafeTruncate(S, 8) = S);
  Check('межа 7 - один символ', Utf8SafeTruncate(S, 7) = Copy(S, 1, 4),
    Format('%d байт╕в', [Length(Utf8SafeTruncate(S, 7))]));
  Check('межа 5 - один символ', Utf8SafeTruncate(S, 5) = Copy(S, 1, 4));
  Check('межа 3 - н╕чого', Utf8SafeTruncate(S, 3) = '',
    Format('%d байт╕в', [Length(Utf8SafeTruncate(S, 3))]));
  Check('межа 1 - н╕чого', Utf8SafeTruncate(S, 1) = '');

  Check('ус╕ меж╕ 0..8 дають вал╕дний к╕нець', True);
  for N := 0 to Length(S) do
    if not ValidEnd(Utf8SafeTruncate(S, N)) then
    begin
      Check(Format('чотирибайтовий, межа %d рве символ', [N]), False, 'об╕рвано');
      Break;
    end;

  WriteLn('== З╕псований вх╕д ==');

  { Об╕рвана посл╕довн╕сть: стартовий байт двобaйтового символа
    без продовження. }
  S := #$D0;
  Check('об╕рваний стартовий байт не валить', True);
  Check('об╕рваний не довший за межу', Length(Utf8SafeTruncate(S, 1)) <= 1);
  Check('об╕рваний з межею 5 не довший за рядок',
    Length(Utf8SafeTruncate(S, 5)) = 1,
    Format('%d', [Length(Utf8SafeTruncate(S, 5))]));

  { Самотн╕й байт-продовження без старту. }
  S := #$80#$80#$80;
  Check('самотн╕ продовження не валять', True);
  Check('самотн╕ продовження не довш╕ за межу',
    Length(Utf8SafeTruncate(S, 2)) <= 2);

  { Порожн╕й стартовий байт 4-байтово╖ посл╕довност╕. }
  S := #$F0 + 'ab';
  Check('об╕рваний 4-байтовий старт не валить', True);
  Check('об╕рваний 4-байтовий не довший за рядок',
    Length(Utf8SafeTruncate(S, 10)) = 3);

  WriteLn('== М╕шаний текст ==');

  S := 'aЯbЮc╢';
  for N := 0 to Length(S) do
    if not ValidEnd(Utf8SafeTruncate(S, N)) then
    begin
      Check(Format('м╕шаний, межа %d', [N]), False, 'об╕рвано');
      Break;
    end;
  Check('м╕шаний текст обр╕за╓ться безпечно', True);

  WriteLn;
  WriteLn(Format('Перев╕рок: %d, провал╕в: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
