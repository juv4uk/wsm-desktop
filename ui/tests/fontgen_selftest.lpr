{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_fontgen на справжньому джерел╕ шрифту ui/fonts/vyshneva.txt:
  розб╕р не пада╓, л╕тера-зам╕на ╓, пошук за кодом працю╓, рендер да╓ текст. }
program fontgen_selftest;

{$mode objfpc}{$H+}{$IFDEF WSM_CODEPAGE_KOI8U}{$CODEPAGE 21866}{$ENDIF}

uses
  SysUtils, Classes, vy_fontgen;

var
  Failures: LongInt;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

function ReadAll(const Path: string; out Text: string): Boolean;
var
  L: TStringList;
begin
  Result := False;
  Text := '';
  L := TStringList.Create;
  try
    try
      L.LoadFromFile(Path);
      Text := L.Text;
      Result := True;
    except
      Result := False;
    end;
  finally
    L.Free;
  end;
end;

const
  FontPath = 'ui/fonts/vyshneva.txt';

var
  Src, Rendered: string;
  G: TGlyphs;
  Raised, Parsed: Boolean;
  ParseErr: string;
begin
  { Внутр╕шн╕й текст - KOI8-U (л╕терали CP21866); локаль ранера да╓ CP_NONE. }
  DefaultSystemCodePage := 21866;
  SetMultiByteConversionCodePage(21866);
  Failures := 0;

  { 1. Порожн╕й текст - виняток: без л╕тери-зам╕ни шрифт нед╕йсний. }
  Raised := False;
  begin
    FontParse('', ParseErr);
    Raised := ParseErr <> '';
  end;
  Check(Raised, 'порожн╕й текст да╓ помилку');

  { 2. Справжн╓ джерело розбира╓ться без винятку. }
  if not ReadAll(FontPath, Src) then
  begin
    WriteLn('FAIL не вдалося прочитати ', FontPath);
    Inc(Failures);
    WriteLn('vy_fontgen selftest: ', Failures, ' збо╖в');
    Halt(Failures);
  end;
  Parsed := True;
  begin
    G := FontParse(Src, ParseErr);
    if ParseErr <> '' then
    begin
      Parsed := False;
      WriteLn('FAIL розб╕р справжнього джерела: ', ParseErr);
      Inc(Failures);
    end;
  end;
  Check(Parsed, 'справжн╓ джерело розбира╓ться');

  if Parsed then
  begin
    { 3. Л╕тера-зам╕на обов'язкова. }
    Check(FontFind(G, $FFFD) >= 0, 'л╕тера-зам╕на U+FFFD присутня');

    { 4. Латинська A ╓ в шрифт╕. }
    Check(FontFind(G, Ord('A')) >= 0, 'л╕тера A присутня');

    { 5. Не╕снуючий код да╓ -1, а не пад╕ння. }
    Check(FontFind(G, $10FFFF) = -1, 'нев╕домий код -> -1');

    { 6. Рендер поверта╓ непорожн╕й текст. }
    Rendered := FontRender(G);
    Check(Length(Rendered) > 0, 'рендер да╓ непорожн╕й текст');
  end;

  WriteLn('vy_fontgen selftest: ', Failures, ' збо╖в');
  if Failures = 0 then
    WriteLn('ус╕ перев╕рки пройдено');
  Halt(Failures);
end.
