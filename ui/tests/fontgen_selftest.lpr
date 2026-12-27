{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 AHAPXICT }
{ Самотест vy_fontgen на справжньому джерелі шрифту ui/fonts/vyshneva.txt:
  розбір не падає, літера-заміна є, пошук за кодом працює, рендер дає текст.
  Збирати з -Fuui/tools (або -Futools, якщо з ui): модуль vy_fontgen лежить
  в ui/tools, а не в ui/src; без цього шляху fpc каже «Can't find unit
  vy_fontgen». }
program fontgen_selftest;

{$mode fpc}{$modeswitch out}{$modeswitch result}{$modeswitch exceptions}{$H+}{$CODEPAGE UTF8}

uses
  {$IFDEF UNIX}cwstring,{$ENDIF}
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
