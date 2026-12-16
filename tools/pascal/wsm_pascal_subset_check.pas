{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Перевірка належності тексту до підмножини Pascal: лексер + розбір.
  Друкує OK або зсув і вид токена, на якому розбір спинився. }
program wsm_pascal_subset_check;

{$mode objfpc}{$H+}

uses
  SysUtils, vp_lexer, vp_parser;

const
  Src1 = 'program P; begin x := 1 + 2 * 3 end.';
  Src2 = 'program P; procedure Q; begin if a < b then c := a else c := b end; ' +
         'begin while a > 0 do a := a - 1 end.';
  Src3 = 'program P; begin repeat a := a + 1 until a = 10 end.';
  Src4 = 'program P; begin x := end.';
  Src5 = 'program P; begin if a then end.';
  Src6 = 'program P; begin x := $FF + 10 end.';

var
  Failures: LongInt;

procedure Run(const Name: PChar; Src: PChar; WantOk: Boolean);
var
  P: TParser;
  Ok: Boolean;
begin
  ParseInit(P, Src, StrLen(Src));
  Ok := ParseProgram(P);
  if Ok = WantOk then
    WriteLn(Name, ': OK (', Ord(Ok), ')')
  else
  begin
    Inc(Failures);
    WriteLn(Name, ': FAIL — очікували ', Ord(WantOk), ', отримали ', Ord(Ok),
      ', зсув ', P.ErrorAt, ', токен ', KindName(P.ErrorKind));
  end;
end;

begin
  Failures := 0;

  Run('вираз', Src1, True);
  Run('умови й цикли', Src2, True);
  Run('repeat', Src3, True);
  Run('шістнадцяткове', Src6, True);

  { Негативні: мають бути відхилені. }
  Run('обірваний вираз', Src4, False);
  Run('if без then', Src5, False);

  WriteLn('vp_check: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
