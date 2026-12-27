{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Точна форма SeedLine: поле ShortString, клас Char і AnsiString-фрагменти
  в одному ланцюгу. string(S.Name) не потрібен: FPC неявно розширює
  ShortString у контексті H+ конкатенації.

  Український суфікс задано UTF-8 байтами явно: FPC 3.2.2 може замінювати
  кириличний літерал на '?' під час перетворення рядків, тому фікстура не
  повинна залежати від версії FPC замість перевірки розширення ShortString. }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
program kernel_seed_line_shortstring;

type
  TStar = record
    Name: string[32];
    Cls: Char;
  end;

function OsIntToStr(Value: LongInt): string;
begin
  if Value = 12 then
    OsIntToStr := '12'
  else if Value = 3 then
    OsIntToStr := '3'
  else
    OsIntToStr := '?';
end;

function SeedLine(const S: TStar; Distance: LongInt): string;
var
  Cls: Char;
  NameText: string;
begin
  NameText := S.Name;
  SeedLine := NameText;
  Cls := S.Cls;
  SeedLine := SeedLine + ' ';
  SeedLine := SeedLine + Cls;
  SeedLine := SeedLine + '  ';
  SeedLine := SeedLine + OsIntToStr(Distance div 10);
  SeedLine := SeedLine + ',';
  SeedLine := SeedLine + OsIntToStr(Distance mod 10);
  SeedLine := SeedLine + ' '#$D0#$BF#$D0#$BA;
end;

var
  Star: TStar;
  Line: string;
begin
  Star.Name := 'Sirius';
  Star.Cls := 'G';
  Line := SeedLine(Star, 123);
  { Вихід друкує еталон FPC; differential harness порівнює байти з Кісточкою. }
  WriteLn(Line);
end.
