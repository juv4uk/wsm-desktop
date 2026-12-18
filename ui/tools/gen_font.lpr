{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Перетворю╓ ui/fonts/vyshneva.txt на ui/src/vy_fontdata.pas (чистий FPC, без Python).

    gen_font <кор╕нь репозитор╕ю>           записати vy_fontdata.pas
    gen_font <кор╕нь репозитор╕ю> --check   лише перев╕рити, що файл актуальний
}
program gen_font;

{$mode objfpc}{$H+}

uses
  SysUtils, Classes, vy_fontgen;

function ReadAll(const Path: string): string;
var
  F: TFileStream;
begin
  Result := '';
  if not FileExists(Path) then
    Exit;
  F := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
  try
    SetLength(Result, F.Size);
    if F.Size > 0 then
      F.ReadBuffer(Result[1], F.Size);
  finally
    F.Free;
  end;
end;

var
  Root, Src, Dst, Text, Old, ParseErr: string;
  G: TGlyphs;
  F: TFileStream;
begin
  if ParamCount < 1 then
  begin
    WriteLn(StdErr, #$D7#$C9#$CB#$CF#$D2#$C9#$D3#$D4#$C1#$CE#$CE#$D1': gen_font <'#$CB#$CF#$D2#$A6#$CE#$D8' '#$D2#$C5#$D0#$CF#$DA#$C9#$D4#$CF#$D2#$A6#$C0'> [--check]');
    Halt(2);
  end;
  Root := IncludeTrailingPathDelimiter(ExpandFileName(ParamStr(1)));
  Src := Root + 'ui' + PathDelim + 'fonts' + PathDelim + 'vyshneva.txt';
  Dst := Root + 'ui' + PathDelim + 'src' + PathDelim + 'vy_fontdata.pas';
  try
    G := FontParse(ReadAll(Src), ParseErr);
    if ParseErr <> '' then
    begin
      WriteLn(StdErr, #$F0#$EF#$ED#$E9#$EC#$EB#$E1' '#$FB#$F2#$E9#$E6#$F4#$E1': ', ParseErr);
      Halt(1);
    end;
  except
    on E: Exception do
    begin
      WriteLn(StdErr, #$F0#$EF#$ED#$E9#$EC#$EB#$E1' '#$FB#$F2#$E9#$E6#$F4#$E1': ', E.Message);
      Halt(1);
    end;
  end;
  Text := FontRender(G);
  if (ParamCount >= 2) and (ParamStr(2) = '--check') then
  begin
    Old := ReadAll(Dst);
    if Old <> Text then
    begin
      WriteLn(StdErr, 'vy_fontdata.pas '#$DA#$C1#$D3#$D4#$C1#$D2#$A6#$D7': '#$DA#$C1#$D0#$D5#$D3#$D4#$A6#$D4#$D8' gen_font <'#$CB#$CF#$D2#$A6#$CE#$D8'>');
      Halt(1);
    end;
    WriteLn('vy_fontdata.pas '#$C1#$CB#$D4#$D5#$C1#$CC#$D8#$CE#$C9#$CA'');
    Halt(0);
  end;
  F := TFileStream.Create(Dst, fmCreate);
  try
    F.WriteBuffer(Text[1], Length(Text));
  finally
    F.Free;
  end;
  WriteLn(#$DA#$C1#$D0#$C9#$D3#$C1#$CE#$CF' ui/src/vy_fontdata.pas: ', Length(G), ' '#$CC#$A6#$D4#$C5#$D2'');
end.
