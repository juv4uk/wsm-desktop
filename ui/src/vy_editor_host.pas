{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Host-адаптер редактора (#1473). Єдине місце UI, де редактор торкається файлової
  системи: vy_editfile ізолює SysUtils/Classes від буфера й обробки подій ядра.
}
unit vy_editor_host;

{$mode objfpc}{$H+}

interface

uses
  vy_wm, vy_region;

procedure EditorHostCommand(var Wm: TWm; App, Cmd: LongInt; var Damage: TRegion);
procedure EditorHostPoll(var Wm: TWm; var Damage: TRegion);

implementation

uses
  vy_editbuf, vy_editfile, vy_editor;

procedure EditorHostCommand(var Wm: TWm; App, Cmd: LongInt; var Damage: TRegion);
var
  Path: string;
begin
  if App <> EditorApp then Exit;
  case Cmd of
    EditorCmdSave:
      begin
        Path := EditorCurrentPath;
        if Path = '' then
          EditorSaveAsDialog(Wm, Damage)
        else
          EditorRequestSave(Path);
      end;
    EditorCmdSaveAs:
      EditorSaveAsDialog(Wm, Damage);
  else
    EditorCommand(Wm, Cmd, Damage);
  end;
end;

procedure EditorHostPoll(var Wm: TWm; var Damage: TRegion);
var
  Path, Err: string;
  Buffer: TEditBuf;
begin
  if EditorTakeLoadRequest(Path) then
  begin
    EditInit(Buffer);
    Err := EditLoadFile(Path, Buffer);
    EditorAcceptLoad(Wm, Path, Err, Buffer, Damage);
  end;
  if EditorTakeSaveRequest(Path, Buffer) then
  begin
    Err := EditSaveFile(Path, Buffer);
    EditorFinishSave(Wm, Path, Err, Buffer, Damage);
  end;
end;

end.
