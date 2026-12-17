{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ SPDX-FileCopyrightText: 2026 Vyshnia authors }
{ Самотест аудиту моделі дій: унікальність ідентифікаторів і сполучень. }
program vy_actions_audit_selftest;

{$mode objfpc}{$H+}

uses
  SysUtils, vy_actions, vy_actions_audit;

var
  Failures: LongInt;

procedure Check(const Cond: Boolean; const What: string);
begin
  if not Cond then
  begin
    Inc(Failures);
    WriteLn('FAIL ', What);
  end;
end;

procedure AddAction(var R: TActionRegistry; const Id: string;
  Enabled: Boolean; HasKey: Boolean; Key, Mods: LongInt;
  Contexts: TActionContexts);
var
  Spec: TActionSpec;
  Err: TActionError;
begin
  FillChar(Spec, SizeOf(Spec), 0);
  Spec.Identifier := Id;
  Spec.Caption := Id;
  Spec.Shortcut.Present := HasKey;
  Spec.Shortcut.Key := Key;
  Spec.Shortcut.Modifiers := Mods;
  if Enabled then
    Spec.Availability := aaEnabled
  else
    Spec.Availability := aaDisabled;
  Spec.Group := 'test';
  Spec.Contexts := Contexts;
  ActionRegistryRegister(R, Spec, Err);
end;

var
  R: TActionRegistry;
  A: TActionAuditResult;
begin
  Failures := 0;

  { 1. Чистий реєстр — жодних знахідок. }
  ActionRegistryInit(R);
  AddAction(R, 'a.one', True, True, 10, 0, [acDesk]);
  AddAction(R, 'a.two', True, True, 11, 0, [acDesk]);
  A := ActionAuditRegistry(R);
  Check(A.Count = 0, 'чистий реєстр → 0 знахідок');

  { 2. Однаковий ідентифікатор — знахідка. }
  ActionRegistryInit(R);
  AddAction(R, 'a.same', True, False, 0, 0, [acDesk]);
  AddAction(R, 'a.same', True, False, 0, 0, [acDesk]);
  A := ActionAuditRegistry(R);
  Check(A.Count >= 1, 'однаковий ідентифікатор → знахідка');
  Check(A.Findings[0].Kind = akDuplicateIdentifier, 'і саме цього роду');

  { 3. Спільне сполучення в спільному контексті — знахідка. }
  ActionRegistryInit(R);
  AddAction(R, 'a.k1', True, True, 20, 1, [acDesk]);
  AddAction(R, 'a.k2', True, True, 20, 1, [acDesk, acWindow]);
  A := ActionAuditRegistry(R);
  Check(A.Count >= 1, 'спільне сполучення → знахідка');
  Check(A.Findings[0].Kind = akShortcutConflict, 'і саме цього роду');

  { 4. Те саме сполучення в різних контекстах — не конфлікт. }
  ActionRegistryInit(R);
  AddAction(R, 'a.k3', True, True, 21, 1, [acDesk]);
  AddAction(R, 'a.k4', True, True, 21, 1, [acWindow]);
  A := ActionAuditRegistry(R);
  Check(A.Count = 0, 'різні контексти → не конфлікт');

  { 5. Недоступна дія не створює конфлікту. }
  ActionRegistryInit(R);
  AddAction(R, 'a.k5', True, True, 22, 1, [acDesk]);
  AddAction(R, 'a.k6', False, True, 22, 1, [acDesk]);
  A := ActionAuditRegistry(R);
  Check(A.Count = 0, 'недоступна дія не конфліктує');

  WriteLn('vy_actions_audit selftest: ', Failures, ' збоїв');
  if Failures = 0 then
    WriteLn('усі перевірки пройдено');
  Halt(Failures);
end.
