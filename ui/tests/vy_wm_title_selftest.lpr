{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Самотест vy_wm: заголовок в╕кна не рветься посеред UTF-8 символа.

  Title - string[127]. Пряме присво╓ння р╕же на 127-му байт╕, а
  кирилична л╕тера займа╓ два. У результат╕ останн╕й байт ста╓
  продовженням без старту - той самий дефект, що його знайшов
  тест vy_star з╕ string[24].

  Запуск: vy_wm_title_selftest --selftest }

program vy_wm_title_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, vy_wm;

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

{ Чи ╓ останн╕й байт продовженням UTF-8 без старту. }
function EndsMidChar(const S: string): Boolean;
var
  N, i: LongInt;
begin
  Result := False;
  N := Length(S);
  if N = 0 then
    Exit;
  if (Ord(S[N]) and $C0) <> $80 then
    Exit;
  { Останн╕й байт - продовження. Шука╓мо його стартовий байт. }
  i := N;
  while (i > 0) and ((Ord(S[i]) and $C0) = $80) do
    Dec(i);
  Result := i = 0;
end;

var
  Wm: TWm;
  Long: string;
  i: LongInt;

begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  if (ParamCount = 0) or (ParamStr(1) <> '--selftest') then
  begin
    WriteLn('Використання: vy_wm_title_selftest --selftest');
    Halt(2);
  end;

  WriteLn('== Короткий заголовок не ч╕па╓ться ==');

  WmInit(Wm, 80, 30);
  WmAdd(Wm, 0, 0, 10, 5, 0, 'Ст╕л');
  Check('короткий кириличний заголовок ц╕лий',
    Wm.Win[Wm.Count - 1].Title = 'Ст╕л', Wm.Win[Wm.Count - 1].Title);

  WriteLn('== Довгий кириличний заголовок ==');

  WmInit(Wm, 80, 30);
  Long := '';
  for i := 1 to 100 do
    Long := Long + 'Я';
  WmAdd(Wm, 0, 0, 10, 5, 0, Long);
  Check('заголовок обр╕зано до 127 байт╕в',
    Length(Wm.Win[Wm.Count - 1].Title) <= 127,
    Format('%d', [Length(Wm.Win[Wm.Count - 1].Title)]));
  Check('обр╕зано не посеред символа',
    not EndsMidChar(Wm.Win[Wm.Count - 1].Title),
    Format('довжина %d', [Length(Wm.Win[Wm.Count - 1].Title)]));
  Check('обр╕зано до парно╖ к╕лькост╕ байт╕в',
    (Length(Wm.Win[Wm.Count - 1].Title) mod 2) = 0,
    Format('%d', [Length(Wm.Win[Wm.Count - 1].Title)]));

  WriteLn('== М╕шаний заголовок ==');

  WmInit(Wm, 80, 30);
  Long := '';
  for i := 1 to 60 do
    Long := Long + 'aЯ';
  WmAdd(Wm, 0, 0, 10, 5, 0, Long);
  Check('м╕шаний заголовок не рветься посеред символа',
    not EndsMidChar(Wm.Win[Wm.Count - 1].Title));

  WriteLn('== Порожн╕й заголовок ==');

  WmInit(Wm, 80, 30);
  WmAdd(Wm, 0, 0, 10, 5, 0, '');
  Check('порожн╕й заголовок лиша╓ться порожн╕м',
    Wm.Win[Wm.Count - 1].Title = '');

  WriteLn;
  WriteLn(Format('Перев╕рок: %d, провал╕в: %d', [Checks, Failures]));
  if Failures > 0 then
  begin
    WriteLn('РЕЗУЛЬТАТ: FAIL');
    Halt(1);
  end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
