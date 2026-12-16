{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Host-only I/O bridge for the Pascal editor.
  The editor core only queues open/save requests; this adapter owns vy_editfile
  and the host filesystem. It is intentionally not imported by kernel units.
}
unit vy_editor_host;

{$mode objfpc}{$H+}

interface

procedure EditorHostBind;

implementation

uses
  vy_editor, vy_editfile, vy_wm, vy_region;

procedure EditorHostPump(var Wm: TWm; var Damage: TRegion);
var
  Kind: TEditorIOKind;
  Path, Err: string;
  B: PEditBuf;
begin
  if not EditorTakeIORequest(Kind, Path) then
    Exit;
  B := EditorBuffer;
  if B = nil then
    Exit;
  case Kind of
    eioOpen: Err := EditLoadFile(Path, B^);
    eioSave: Err := EditSaveFile(Path, B^);
  else
    Err := 'Невідома операція з файлом';
  end;
  EditorCompleteIO(Wm, Kind, Path, Err, Damage);
end;

procedure EditorHostBind;
begin
  EditorSetIOHandler(@EditorHostPump);
end;

finalization
  EditorSetIOHandler(nil);

end.
