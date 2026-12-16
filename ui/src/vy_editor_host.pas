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
  vy_editbuf, vy_editfile, vy_editor, vy_scene, vy_fm;

procedure EditorHostCommand(var Wm: TWm; App, Cmd: LongInt; var Damage: TRegion);
var
  Path, Title: string;
  Fm: TCommander;
begin
  if App <> EditorApp then Exit;
  case Cmd of
    EditorCmdOpen:
      begin
        Fm := FilesCommander(Title);
        WmOpenCommander(Wm, Fm, Title, Damage);
      end;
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
