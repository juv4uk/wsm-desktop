{ SPDX-License-Identifier: LicenseRef-Volnist }
{
  Еталонні сцени (#948). Сцена desktop збирається менеджером вікон (віха M1) і
  має бути ідентичною сцені M0: еталон ui/expected/m0-desktop.pbm лишився
  без змін, а тест порівнює його з малюванням по областях.

  Тексту немає: піксельний шрифт з кирилицею ще не вибрано. Назви замінені
  чорними рисками.
}
unit vy_scene;

{$mode objfpc}{$H+}

interface

uses
  vy_frame, vy_wm;

const
  SceneWidth = 120;
  SceneHeight = 80;

{ Назви сцен: empty, rect, desktop. }
function BuildScene(const Name: string; out F: TFrame): Boolean;
{ Створює менеджер із демонстраційними вікнами й малює його в F. }
procedure BuildDesktop(var Wm: TWm; var F: TFrame);

implementation

procedure BuildDesktop(var Wm: TWm; var F: TFrame);
begin
  FrameInit(F, SceneWidth, SceneHeight);
  WmInit(Wm, SceneWidth, SceneHeight);
  WmDemoScene(Wm);
  WmPaintAll(Wm, F);
end;

function BuildScene(const Name: string; out F: TFrame): Boolean;
var
  Wm: TWm;
begin
  Result := True;
  FrameInit(F, SceneWidth, SceneHeight);
  if Name = 'empty' then
    Exit;
  if Name = 'rect' then
  begin
    FillRect(F, 20, 16, 100, 64, PatGray25);
    FrameRect(F, 20, 16, 100, 64, True);
    Exit;
  end;
  if Name <> 'desktop' then
  begin
    Result := False;
    Exit;
  end;
  BuildDesktop(Wm, F);
end;

end.
