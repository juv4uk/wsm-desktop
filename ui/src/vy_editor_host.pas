{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Host bridge for the windowed Pascal editor. Only this adapter imports the
  filesystem implementation; vy_editor and the UI event core stay host-neutral.
}
unit vy_editor_host;

{$mode objfpc}{$H+}

interface

procedure EditorHostBind;

implementation

uses
  vy_editor, vy_editbuf, vy_editfile;

function EditorFileAction(Action: TEditorFileAction; const Path: string;
  var B: TEditBuf): string;
begin
  case Action of
    efaLoad: Result := EditLoadFile(Path, B);
    efaSave: Result := EditSaveFile(Path, B);
  else
    Result := 'Невідома дія файла.';
  end;
end;

procedure EditorHostBind;
begin
  EditorSetFileHandler(@EditorFileAction);
end;

end.
