{ SPDX-License-Identifier: LicenseRef-Volnist }
{ Команди інсталятора в реєстрі Вишні.

  Інсталятор не має власного меню. Його дії — це звичайні команди
  глобального меню: вони реєструються в TCmdRegistry поряд зі
  стандартними ('close', 'zoom', 'next-window', 'menu', 'dock').

  Модуль залежить лише від vy_cmd і inst_steps: жодного малювання,
  жодного циклу подій. Хто і коли викликає команду — вирішує Вишня.

  ADR 0012. }

unit inst_cmds;

{$mode objfpc}{$H+}

interface

uses
  vy_cmd, inst_steps;

const
  { Специфікації клавіш для команд інсталятора.
    Формат той самий, що у стандартних команд Вишні: 'ctrl+w', 'alt+tab'. }
  InstBackSpec    = 'alt+left';
  InstNextSpec    = 'alt+right';
  InstCancelSpec  = 'esc';
  InstPreviewSpec = 'f5';
  InstJournalSpec = 'f8';

  { Ідентифікатори в реєстрі. Префікс inst. відділяє наші команди
    від стандартних — імена не перетинаються. }
  InstBackId    = 'inst.back';
  InstNextId    = 'inst.next';
  InstCancelId  = 'inst.cancel';
  InstPreviewId = 'inst.preview';
  InstJournalId = 'inst.journal';

{ Зареєструвати команди інсталятора в реєстрі.
  Повертає порожній рядок, якщо все гаразд, або текст помилки —
  якщо місця в реєстрі не стало. }
function RegisterInstallerCommands(var R: TCmdRegistry): string;

{ Ідентифікатор команди реєстру для нашої дії. }
function CommandIdFor(aCmd: TCommandId): string;

{ Специфікація клавіші для нашої дії. }
function CommandSpecFor(aCmd: TCommandId): string;

implementation

function CommandIdFor(aCmd: TCommandId): string;
begin
  case aCmd of
    cmdBack:    Result := InstBackId;
    cmdNext:    Result := InstNextId;
    cmdCancel:  Result := InstCancelId;
    cmdPreview: Result := InstPreviewId;
    cmdJournal: Result := InstJournalId;
  else
    Result := '';
  end;
end;

function CommandSpecFor(aCmd: TCommandId): string;
begin
  case aCmd of
    cmdBack:    Result := InstBackSpec;
    cmdNext:    Result := InstNextSpec;
    cmdCancel:  Result := InstCancelSpec;
    cmdPreview: Result := InstPreviewSpec;
    cmdJournal: Result := InstJournalSpec;
  else
    Result := '';
  end;
end;

function RegisterInstallerCommands(var R: TCmdRegistry): string;
var
  c: TCommandId;
  err: string;
begin
  Result := '';
  for c := Low(TCommandId) to High(TCommandId) do
  begin
    err := RegisterCommand(R, CommandIdFor(c), CommandSpecFor(c));
    if (err <> '') and (Result = '') then
      Result := err;
  end;
end;

end.
