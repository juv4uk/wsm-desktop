{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Читання й запис файла для буфера редактора (#1472). Запис атомарний: спершу сус╕дн╕й
  тимчасовий файл ╕з fsync, пот╕м перейменування. Окремо в╕д vy_editbuf, щоб буфер не
  залежав в╕д файлово╖ системи.
}
unit vy_editfile;

{$mode objfpc}{$H+}

interface

uses
  vy_editbuf;

const
  EditFileMax = 16 * 1024 * 1024;

{ '' або причина; при помилц╕ буфер не зм╕ню╓ться. }
function EditLoadFile(const Path: string; var B: TEditBuf): string;
{ '' або причина; при помилц╕ старий файл лиша╓ться ц╕лим. }
function EditSaveFile(const Path: string; var B: TEditBuf): string;

implementation

uses
  SysUtils, Classes{$IFDEF UNIX}, BaseUnix{$ENDIF};

function EditLoadFile(const Path: string; var B: TEditBuf): string;
var
  F: TFileStream;
  Text: string;
  {$IFDEF UNIX}
  St: Stat;
  {$ENDIF}
begin
  Result := '';
  {$IFDEF UNIX}
  { канал чи пристр╕й зам╕сть файла п╕дв╕сив би систему }
  if (FpStat(Path, St) <> 0) or not FpS_ISREG(St.st_mode) then
    Exit(#$CE#$C5' '#$DA#$D7#$C9#$DE#$C1#$CA#$CE#$C9#$CA' '#$C6#$C1#$CA#$CC': ' + Path);
  {$ENDIF}
  Text := '';
  try
    F := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
    try
      if F.Size > EditFileMax then
        Exit(#$C6#$C1#$CA#$CC' '#$DA#$C1#$D7#$C5#$CC#$C9#$CB#$C9#$CA': ' + Path);
      SetLength(Text, F.Size);
      if F.Size > 0 then
        F.ReadBuffer(Text[1], F.Size);
    finally
      F.Free;
    end;
  except
    on E: Exception do
      Exit(#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D8' '#$D0#$D2#$CF#$DE#$C9#$D4#$C1#$D4#$C9' ' + Path + ': ' + E.Message);
  end;
  EditSetText(B, Text);
end;

function EditSaveFile(const Path: string; var B: TEditBuf): string;
var
  Target, Tmp, Data: string;
  H: THandle;
  N, Done: LongInt;
  {$IFDEF UNIX}
  St: Stat;
  Link: string;
  I: LongInt;
  {$ENDIF}
begin
  Target := Path;
  {$IFDEF UNIX}
  { посилання лиша╓ться посиланням: пишемо в те, на що воно вказу╓ }
  for I := 1 to 16 do
  begin
    Link := FpReadLink(Target);
    if Link = '' then
      Break;
    if Link[1] = '/' then
      Target := Link
    else
      Target := ExtractFilePath(Target) + Link;
  end;
  {$ENDIF}
  Data := EditGetText(B);
  Tmp := Target + '.vy-tmp';
  H := FileCreate(Tmp);
  if H = THandle(-1) then
    Exit(#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D8' '#$D3#$D4#$D7#$CF#$D2#$C9#$D4#$C9' ' + Tmp);
  Done := 0;
  while Done < Length(Data) do
  begin
    N := FileWrite(H, Data[Done + 1], Length(Data) - Done);
    if N <= 0 then
    begin
      FileClose(H);
      DeleteFile(Tmp);
      Exit(#$DA#$C1#$D0#$C9#$D3' '#$CE#$C5' '#$DA#$C1#$D7#$C5#$D2#$DB#$C5#$CE#$CF': ' + Target);
    end;
    Inc(Done, N);
  end;
  if not FileFlush(H) then
  begin
    FileClose(H);
    DeleteFile(Tmp);
    Exit(#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D8' '#$D3#$CB#$C9#$CE#$D5#$D4#$C9' '#$CE#$C1' '#$C4#$C9#$D3#$CB': ' + Target);
  end;
  FileClose(H);
  {$IFDEF UNIX}
  if FpStat(Target, St) = 0 then
    FpChmod(Tmp, St.st_mode and &7777);   { права старого файла лишаються }
  {$ENDIF}
  {$IFDEF WINDOWS}
  DeleteFile(Target);      { Windows не п╕дм╕ня╓ наявний файл перейменуванням; лише для розробки }
  {$ENDIF}
  if not RenameFile(Tmp, Target) then
  begin
    DeleteFile(Tmp);
    Exit(#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D8' '#$DA#$C1#$CD#$A6#$CE#$C9#$D4#$C9' ' + Target);
  end;
  EditMarkSaved(B);
  Result := '';
end;

end.
