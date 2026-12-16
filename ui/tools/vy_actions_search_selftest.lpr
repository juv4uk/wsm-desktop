program vy_actions_search_selftest;
{$mode objfpc}{$H+}
uses SysUtils, vy_actions, vy_actions_search;
var
  R: TActionRegistry;
  E: TActionError;
  Fails, Checks: LongInt;

procedure Check(const N: string; C: Boolean);
begin
  Inc(Checks);
  if C then WriteLn('  PASS  ', N)
  else begin WriteLn('  FAIL  ', N); Inc(Fails); end;
end;

procedure Add(const Id, Cap: string);
var S: TActionSpec;
begin
  S.Identifier := Id; S.Caption := Cap;
  S.Shortcut.Present := False;
  S.Availability := aaEnabled; S.DisabledReason := '';
  S.Checked := False; S.Group := 'test'; S.Order := 0;
  S.Contexts := [acDesk];
  ActionRegistryRegister(R, S, E);
end;

var Res: TSearchResult;
begin
  Fails := 0; Checks := 0;
  WriteLn('== Пошук дій ==');
  ActionRegistryInit(R);
  Add('file.copy', 'Копіювати');
  Add('file.paste', 'Вставити');
  Add('system.shutdown', 'Вимкнути');

  Res := SearchActions(R, 'коп');
  Check('знайдено за підписом', Res.Count = 1);
  Check('це саме Копіювати',
    (Res.Count = 1) and (R.Items[Res.Hits[0].Index].Identifier = 'file.copy'));

  Res := SearchActions(R, 'paste');
  Check('знайдено за ідентифікатором', Res.Count = 1);

  Res := SearchActions(R, '');
  Check('порожній запит повертає все', Res.Count = 3);

  Res := SearchActions(R, 'zzz');
  Check('нічого не знайдено', Res.Count = 0);

  Res := SearchActions(R, 'file.');
  Check('спільний префікс — два', Res.Count = 2);

  WriteLn;
  WriteLn(Format('Перевірок: %d, провалів: %d', [Checks, Fails]));
  if Fails > 0 then begin WriteLn('РЕЗУЛЬТАТ: FAIL'); Halt(1); end;
  WriteLn('РЕЗУЛЬТАТ: OK');
end.
