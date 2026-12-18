{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Сп╕льна power-група для в╕кон, як╕ ще не мають власно╖ системно╖ секц╕╖.
  Це лише подання модел╕ vy_actions_system: до реального power-backend
  обидва пункти видим╕, але disabled. Н╕якого другого меню чи executor-а.
}
unit vy_actions_power_menu;

{$mode objfpc}{$H+}

interface

uses
  vy_wm, vy_actions, vy_actions_system;

{ Дода╓ системн╕ пункти в "Файл". Спочатку перев╕ря╓ всю м╕стк╕сть ╕ модель,
  тому при в╕дмов╕ меню залиша╓ться незм╕неним. }
function AppendSystemPowerActions(var Wm: TWm; App: LongInt;
  const Capability: TPowerCapability; out Error: TActionError): Boolean;

implementation

function ShortReason(const Action: TActionSpec): TActionReason;
begin
  if Action.DisabledReason = ReasonNoKernel then
    Result := #$EE#$C5#$CD#$C1#$A4' '#$D1#$C4#$D2#$C1''
  else
    Result := #$F0#$CF#$D4#$D2#$A6#$C2#$CE#$C5' '#$D1#$C4#$D2#$CF'';
end;

function AppendSystemPowerActions(var Wm: TWm; App: LongInt;
  const Capability: TPowerCapability; out Error: TActionError): Boolean;
var
  Specs: TSystemActionSpecs;
  Action: TActionSpec;
  I, Existing, Required: LongInt;
begin
  Result := False;
  Error := '';

  if (App < 0) or (App >= AppMax) then
  begin
    Error := #$CE#$C5#$D7#$A6#$C4#$CF#$CD#$C9#$CA' AppId '#$C4#$CC#$D1' '#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$CF#$C7#$CF' '#$CD#$C5#$CE#$C0'';
    Exit;
  end;

  Existing := Wm.Apps[App].MenuCount[0];
  if (Existing < 0) or (Existing > MenuItemMax) then
  begin
    Error := #$D0#$CF#$DB#$CB#$CF#$C4#$D6#$C5#$CE#$C1' '#$CB#$A6#$CC#$D8#$CB#$A6#$D3#$D4#$D8' '#$D0#$D5#$CE#$CB#$D4#$A6#$D7' '#$CD#$C5#$CE#$C0' "'#$E6#$C1#$CA#$CC'"';
    Exit;
  end;

  if not BuildSystemActionSpecs(Capability, Specs, Error) then
    Exit;

  { До реального виконавця не можна показати жодну power-д╕ю активною. }
  for I := Low(Specs) to High(Specs) do
    if Specs[I].Availability <> aaDisabled then
    begin
      Error := 'power-backend '#$CE#$C5' '#$D0#$A6#$C4#$CB#$CC#$C0#$DE#$C5#$CE#$CF'; '#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$A6' '#$C4#$A6#$A7' '#$CD#$C1#$C0#$D4#$D8' '#$CC#$C9#$DB#$C1#$D4#$C9#$D3#$D1' disabled';
      Exit;
    end;

  Required := Length(Specs);
  if Existing > 0 then
    Inc(Required);
  if Existing > MenuItemMax - Required then
  begin
    Error := #$D5' '#$CD#$C5#$CE#$C0' "'#$E6#$C1#$CA#$CC'" '#$CE#$C5#$CD#$C1#$A4' '#$CD#$A6#$D3#$C3#$D1' '#$C4#$CC#$D1' '#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$C9#$C8' power-'#$C4#$A6#$CA'';
    Exit;
  end;

  if (Existing > 0) and
     not WmAppAddItem(Wm, App, 0, '-', '', MiSeparator) then
  begin
    Error := #$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$C4#$CF#$C4#$C1#$D4#$C9' '#$D2#$CF#$DA#$C4#$A6#$CC#$C0#$D7#$C1#$DE' '#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$C9#$C8' '#$C4#$A6#$CA'';
    Exit;
  end;

  for I := Low(Specs) to High(Specs) do
  begin
    Action := Specs[I];
    if not WmAppAddItem(Wm, App, 0, Action.Caption,
      ShortReason(Action), MiDisabled) then
    begin
      Error := #$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$C4#$CF#$C4#$C1#$D4#$C9' '#$D3#$C9#$D3#$D4#$C5#$CD#$CE#$D5' '#$C4#$A6#$C0': ' + Action.Identifier;
      Exit;
    end;
  end;

  Result := True;
end;
end.
