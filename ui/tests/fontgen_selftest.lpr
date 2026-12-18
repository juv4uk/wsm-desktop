{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Самотест vy_fontgen на справжньому джерел╕ шрифту ui/fonts/vyshneva.txt:
  розб╕р не пада╓, л╕тера-зам╕на ╓, пошук за кодом працю╓, рендер да╓ текст. }
program fontgen_selftest;

{$mode objfpc}{$H+}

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
  Failures := 0;

  { 1. Порожн╕й текст - виняток: без л╕тери-зам╕ни шрифт нед╕йсний. }
  Raised := False;
  begin
    FontParse('', ParseErr);
    Raised := ParseErr <> '';
  end;
  Check(Raised, #$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D4#$C5#$CB#$D3#$D4' '#$C4#$C1#$A4' '#$D0#$CF#$CD#$C9#$CC#$CB#$D5'');

  { 2. Справжн╓ джерело розбира╓ться без винятку. }
  if not ReadAll(FontPath, Src) then
  begin
    WriteLn('FAIL '#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D0#$D2#$CF#$DE#$C9#$D4#$C1#$D4#$C9' ', FontPath);
    Inc(Failures);
    WriteLn('vy_fontgen selftest: ', Failures, ' '#$DA#$C2#$CF#$A7#$D7'');
    Halt(Failures);
  end;
  Parsed := True;
  begin
    G := FontParse(Src, ParseErr);
    if ParseErr <> '' then
    begin
      Parsed := False;
      WriteLn('FAIL '#$D2#$CF#$DA#$C2#$A6#$D2' '#$D3#$D0#$D2#$C1#$D7#$D6#$CE#$D8#$CF#$C7#$CF' '#$C4#$D6#$C5#$D2#$C5#$CC#$C1': ', ParseErr);
      Inc(Failures);
    end;
  end;
  Check(Parsed, #$D3#$D0#$D2#$C1#$D7#$D6#$CE#$A4' '#$C4#$D6#$C5#$D2#$C5#$CC#$CF' '#$D2#$CF#$DA#$C2#$C9#$D2#$C1#$A4#$D4#$D8#$D3#$D1'');

  if Parsed then
  begin
    { 3. Л╕тера-зам╕на обов'язкова. }
    Check(FontFind(G, $FFFD) >= 0, #$CC#$A6#$D4#$C5#$D2#$C1'-'#$DA#$C1#$CD#$A6#$CE#$C1' U+FFFD '#$D0#$D2#$C9#$D3#$D5#$D4#$CE#$D1'');

    { 4. Латинська A ╓ в шрифт╕. }
    Check(FontFind(G, Ord('A')) >= 0, #$CC#$A6#$D4#$C5#$D2#$C1' A '#$D0#$D2#$C9#$D3#$D5#$D4#$CE#$D1'');

    { 5. Не╕снуючий код да╓ -1, а не пад╕ння. }
    Check(FontFind(G, $10FFFF) = -1, #$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' '#$CB#$CF#$C4' -> -1');

    { 6. Рендер поверта╓ непорожн╕й текст. }
    Rendered := FontRender(G);
    Check(Length(Rendered) > 0, #$D2#$C5#$CE#$C4#$C5#$D2' '#$C4#$C1#$A4' '#$CE#$C5#$D0#$CF#$D2#$CF#$D6#$CE#$A6#$CA' '#$D4#$C5#$CB#$D3#$D4'');
  end;

  WriteLn('vy_fontgen selftest: ', Failures, ' '#$DA#$C2#$CF#$A7#$D7'');
  if Failures = 0 then
    WriteLn(#$D5#$D3#$A6' '#$D0#$C5#$D2#$C5#$D7#$A6#$D2#$CB#$C9' '#$D0#$D2#$CF#$CA#$C4#$C5#$CE#$CF'');
  Halt(Failures);
end.
