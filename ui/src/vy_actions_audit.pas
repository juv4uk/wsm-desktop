{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Аудит моделі дій: одне оголошення — один вхід (#1700).

  Перевіряє дві речі, які інакше ловляться лише руками:

  1. Ідентифікатор дії унікальний у межах усієї системи. Дві дії з тим
     самим ідентифікатором у різних програмах — це не «дві дії», а
     плутанина: пошук і сполучення знайдуть випадкову з них.

  2. Два різні доступні дії не ділять одне сполучення в тому самому
     контексті. Недоступні дії не рахуються: вони й так не спрацюють,
     і забороняти через них оголошення означало б ламати меню.

  Аудит нічого не змінює: він лише каже, що не так. }

unit vy_actions_audit;

{$mode objfpc}{$H+}

interface

uses
  vy_actions;

const
  ActionAuditMax = 32;
  ActionAuditTextMax = 127;

type
  TActionAuditKind = (
    akDuplicateIdentifier,
    akShortcutConflict
  );

  TActionAuditFinding = record
    Kind: TActionAuditKind;
    First: string[ActionIdentifierMax];
    Second: string[ActionIdentifierMax];
    Text: string[ActionAuditTextMax];
  end;

  TActionAuditResult = record
    Count: LongInt;
    Findings: array[0..ActionAuditMax - 1] of TActionAuditFinding;
  end;

{ Аудит одного реєстру. Друга програма не потрібна: усе в межах реєстру. }
function ActionAuditRegistry(const Registry: TActionRegistry): TActionAuditResult;

{ Додає знахідки одного реєстру до спільного результату; Owner — для тексту. }
procedure ActionAuditAppend(var Result: TActionAuditResult;
  const Registry: TActionRegistry; const Owner: string);

implementation

procedure AddFinding(var R: TActionAuditResult; Kind: TActionAuditKind;
  const First, Second, Text: string);
begin
  if R.Count >= ActionAuditMax then
    Exit;
  R.Findings[R.Count].Kind := Kind;
  R.Findings[R.Count].First := First;
  R.Findings[R.Count].Second := Second;
  R.Findings[R.Count].Text := Text;
  Inc(R.Count);
end;

function ShortcutsClash(const A, B: TActionSpec): Boolean;
begin
  Result := A.Shortcut.Present and B.Shortcut.Present and
    (A.Shortcut.Key = B.Shortcut.Key) and
    (A.Shortcut.Modifiers = B.Shortcut.Modifiers) and
    (A.Contexts * B.Contexts <> []);
end;

function ActionAuditRegistry(const Registry: TActionRegistry): TActionAuditResult;
var
  I, J: LongInt;
begin
  Result.Count := 0;

  { 1. Однакові ідентифікатори. }
  for I := 0 to Registry.Count - 1 do
    for J := I + 1 to Registry.Count - 1 do
      if Registry.Items[I].Identifier = Registry.Items[J].Identifier then
        AddFinding(Result, akDuplicateIdentifier,
          Registry.Items[I].Identifier, Registry.Items[J].Identifier,
          'ідентифікатор оголошено двічі');

  { 2. Спільне сполучення в спільному контексті. }
  for I := 0 to Registry.Count - 1 do
    for J := I + 1 to Registry.Count - 1 do
      if (Registry.Items[I].Availability = aaEnabled) and
         (Registry.Items[J].Availability = aaEnabled) and
         ShortcutsClash(Registry.Items[I], Registry.Items[J]) then
        AddFinding(Result, akShortcutConflict,
          Registry.Items[I].Identifier, Registry.Items[J].Identifier,
          'одне сполучення у двох доступних дій');
end;

procedure ActionAuditAppend(var Result: TActionAuditResult;
  const Registry: TActionRegistry; const Owner: string);
var
  Local: TActionAuditResult;
  I: LongInt;
begin
  Local := ActionAuditRegistry(Registry);
  for I := 0 to Local.Count - 1 do
  begin
    if Result.Count >= ActionAuditMax then
      Exit;
    Result.Findings[Result.Count] := Local.Findings[I];
    Result.Findings[Result.Count].Text := Owner + ': ' + Local.Findings[I].Text;
    Inc(Result.Count);
  end;
end;

end.
