{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Host-only I/O bridge for the Pascal editor.
  Editor core queues open/save/build requests; this adapter owns filesystem access
  and the asynchronous FPC child process. It is never imported by kernel units.
}
unit vy_editor_host;

{$mode objfpc}{$H+}

interface

procedure EditorHostBind;

implementation

uses
  SysUtils, vy_editor, vy_editfile, vy_fpc_host, vy_fpc_output, vy_wm, vy_region;

procedure EditorHostPump(var Wm: TWm; var Damage: TRegion);
var
  Kind: TEditorIOKind;
  Path, Err, Line: string;
  B: PEditBuf;
  Finished, HasLine: Boolean;
  ExitCode, LinesRead: LongInt;
  Diagnostic: TFpcDiagnostic;
begin
  if EditorTakeBuildCancel then
    FpcHostCancel;

  if EditorTakeIORequest(Kind, Path) then
  begin
    case Kind of
      eioOpen, eioSave:
        begin
          B := EditorBuffer;
          if B <> nil then
          begin
            if Kind = eioOpen then
              Err := EditLoadFile(Path, B^)
            else
              Err := EditSaveFile(Path, B^);
            EditorCompleteIO(Wm, Kind, Path, Err, Damage);
          end;
        end;
      eioBuild:
        begin
          EditorBuildStarted(Wm, Damage);
          FpcHostStartSource(Path, Err);
          if Err <> '' then
            EditorBuildFinished(Wm, 1, False, Err, Damage);
        end;
    end;
  end;

  { Один виклик циклу читає лише вже наявні байти; очікування на FPC тут немає. }
  LinesRead := 0;
  while FpcHostActive and (LinesRead < 64) do
  begin
    HasLine := FpcHostPoll(Line, Finished, ExitCode);
    if HasLine then
    begin
      Inc(LinesRead);
      if FpcParseDiagnostic(Line, Diagnostic) then
      begin
        Diagnostic.Path := FpcHostResolveSourcePath(Diagnostic.Path);
        EditorBuildDiagnostic(Wm, Diagnostic, Damage);
      end
      else
        EditorBuildOutput(Wm, Line, Damage);
      Continue;
    end;
    if Finished then
      EditorBuildFinished(Wm, ExitCode, FpcHostWasCancelled, '', Damage);
    Break;
  end;
end;

procedure EditorHostBind;
begin
  EditorSetIOHandler(@EditorHostPump);
end;

finalization
  EditorSetIOHandler(nil);

end.
