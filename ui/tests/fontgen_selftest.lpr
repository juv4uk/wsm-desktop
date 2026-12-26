{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест vy_fontgen на справжньому джерелі шрифту ui/fonts/vyshneva.txt:
  розбір не падає, літера-заміна є, пошук за кодом працює, рендер дає текст.
  Збирати з -Fuui/tools (або -Futools, якщо з ui): модуль vy_fontgen лежить
  в ui/tools, а не в ui/src; без цього шляху fpc каже «Can't find unit
  vy_fontgen». }
program fontgen_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
  SysUtils, vy_fontgen;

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
  F: File;
  Size, I, Start: LongInt;
  Raw: string;
begin
  Result := False;
  Text := '';
  Assign(F, Path);
  {$I-}
  Reset(F, 1);
  {$I+}
  if IOResult <> 0 then
    Exit;
  Size := FileSize(F);
  if Size > 0 then
  begin
    SetLength(Raw, Size);
    BlockRead(F, Raw[1], Size);
  end;
  Close(F);
  { Те саме, що TStringList.Text: рядки через #10 і #10 у кінці. }
  Start := 1;
  I := 1;
  while I <= Length(Raw) do
  begin
    if (Raw[I] = #13) or (Raw[I] = #10) then
    begin
      Text := Text + Copy(Raw, Start, I - Start) + #10;
      if (Raw[I] = #13) and (I < Length(Raw)) and (Raw[I + 1] = #10) then
        Inc(I);
      Start := I + 1;
    end;
    Inc(I);
  end;
  if Start <= Length(Raw) then
    Text := Text + Copy(Raw, Start, Length(Raw) - Start + 1) + #10;
  Result := True;
end;

const
  FontPath = 'ui/fonts/vyshneva.txt';

var
  Src, Rendered: string;
  G: TGlyphs;
  Raised, Parsed: Boolean;
  ParseErr: string;
begin
  { Внутрішній текст - UTF-8 (літерали CP65001); локаль ранера дає CP_NONE. }
  DefaultSystemCodePage := CP_UTF8;
  SetMultiByteConversionCodePage(CP_UTF8);
  Failures := 0;

  { 1. Порожній текст - виняток: без літери-заміни шрифт недійсний. }
  Raised := False;
  begin
    FontParse('', ParseErr);
    Raised := ParseErr <> '';
  end;
  Check(Raised, 'порожній текст дає помилку');

  { 2. Справжнє джерело розбирається без винятку. }
  if not ReadAll(FontPath, Src) then
  begin
    WriteLn('FAIL не вдалося прочитати ', FontPath);
    Inc(Failures);
    WriteLn('vy_fontgen selftest: ', Failures, ' збоїв');
    Halt(Failures);
  end;
  Parsed := True;
  begin
    G := FontParse(Src, ParseErr);
    if ParseErr <> '' then
    begin
      Parsed := False;
      WriteLn('FAIL розбір справжнього джерела: ', ParseErr);
      Inc(Failures);
    end;
  end;
  Check(Parsed, 'справжнє джерело розбирається');

  if Parsed then
  begin
    { 3. Літера-заміна обов'язкова. }
    Check(FontFind(G, $FFFD) >= 0, 'літера-заміна U+FFFD присутня');

    { 4. Латинська A є в шрифті. }
    Check(FontFind(G, Ord('A')) >= 0, 'літера A присутня');

    { 5. Неіснуючий код дає -1, а не падіння. }
    Check(FontFind(G, $10FFFF) = -1, 'невідомий код -> -1');

    { 6. Рендер повертає непорожній текст. }
    Rendered := FontRender(G);
    Check(Length(Rendered) > 0, 'рендер дає непорожній текст');
  end;

  WriteLn('vy_fontgen selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
