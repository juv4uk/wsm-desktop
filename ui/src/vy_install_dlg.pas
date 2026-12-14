{ SPDX-License-Identifier: LicenseRef-Volnist }
{ SPDX-FileCopyrightText: 2026 WSM Desktop authors }
{ Прив'язка моделі інсталятора до діалогу Вишні (ADR 0017).
  Лише заповнює TDialog наявними DlgLabel/DlgButton; вікно відкриває система
  через WmAddDialog. Жодного власного циклу подій, жодного запису на диск. }
unit vy_install_dlg;

{$MODE OBJFPC}{$H+}

interface

uses
  SysUtils, vy_ctrl, vy_install;

const
  { Ліміт vy_ctrl — 16 елементів на діалог. }
  DlgMaxItems = 16;

{ Заповнює діалог оглядовими кроками: Ціль, Розмітка, Згода.
  Вікно відкриває система. }
procedure InstallerBuildPreview(var D: TDialog; const State: TInstallerState);

{ Причина, чому крок вимкнено; порожній рядок — крок доступний. }
function InstallerStepNote(const State: TInstallerState;
  Step: TInstallerPreviewStep): string;

implementation

function StepName(Step: TInstallerPreviewStep): string;
begin
  case Step of
    isTargetPreview:    Result := 'Ціль (диск)';
    isPartitionPreview: Result := 'Розмітка';
    isConsentPreview:   Result := 'Згода';
  else
    Result := '';
  end;
end;

function InstallerStepNote(const State: TInstallerState;
  Step: TInstallerPreviewStep): string;
begin
  if InstallerStepAvailable(State, Step) then
    Result := ''
  else
    Result := InstallerStepDisabledReason(State, Step);
end;

procedure InstallerBuildPreview(var D: TDialog; const State: TInstallerState);
var
  Y: LongInt;
  Note: string;
  Only: string;

  procedure Row(Step: TInstallerPreviewStep);
  begin
    if D.Count >= DlgMaxItems - 2 then Exit;
    Note := InstallerStepNote(State, Step);
    if Note = '' then
      DlgLabel(D, 0, Y, StepName(Step) + ' — доступно')
    else
      DlgLabel(D, 0, Y, StepName(Step) + ' — вимкнено: ' + Note);
    Inc(Y);
  end;

begin
  DlgInit(D);
  Y := 0;

  Only := InstallerPreviewOnlyReason(State);
  if Only <> '' then
  begin
    DlgLabel(D, 0, Y, 'Лише попередній перегляд');
    Inc(Y);
    DlgLabel(D, 0, Y, Only);
    Inc(Y, 2);
  end;

  Row(isTargetPreview);
  Row(isPartitionPreview);
  Row(isConsentPreview);

  { Безпечний фокус: «Скасувати» першою і типовою. }
  if D.Count < DlgMaxItems then
    DlgButton(D, 0, 11, 12, 'Скасувати', Ord(icCancel), True);
  if (D.Count < DlgMaxItems) and InstallerCommandEnabled(State, icNext) then
    DlgButton(D, 14, 11, 10, 'Далі', Ord(icNext), False);
end;

end.
