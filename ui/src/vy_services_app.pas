{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  В╕кно стану служб. Воно не керу╓ демоном: ╓дина д╕я - повторно прочитати
  статус. Реальний транспорт Shepherd ╕зольований у vy_services_host.
}
unit vy_services_app;

{$mode objfpc}{$H+}{$codepage UTF8}

interface

uses
  vy_actions;

const
  ServicesSourceId = 'shepherd.root';
  ServicesActionRefresh = 'services.refresh';
  ServicesItemsMax = 64;

type
  TServicesItem = record
    Name: string[31];
    Status: string[15];
    Failures: LongInt;
    OneShot: Boolean;
    Respawn: Boolean;
    Enabled: Boolean;
    Transient: Boolean;
    MessageText: string[63];
  end;

  TServicesSnapshot = record
    Count: LongInt;
    Total: LongInt;
    Item: array[0..ServicesItemsMax - 1] of TServicesItem;
  end;

  TServicesReader = function(out Snapshot: TServicesSnapshot;
    out ErrorText: string): Boolean;

procedure ServicesSetReader(Reader: TServicesReader);
function ServicesRegister: LongInt;
function ServicesRead(out Snapshot: TServicesSnapshot;
  out ErrorText: string; out Loaded: Boolean): Boolean;

implementation

uses
  vy_cells, vy_app, vy_os;

var
  Me: LongInt = -1;
  ReaderProc: TServicesReader = nil;
  CurrentSnapshot: TServicesSnapshot;
  CurrentError: string[127] = '';
  HasSnapshot: Boolean = False;

procedure ServicesSetReader(Reader: TServicesReader);
begin
  ReaderProc := Reader;
end;

function ServicesRead(out Snapshot: TServicesSnapshot;
  out ErrorText: string; out Loaded: Boolean): Boolean;
begin
  Snapshot := CurrentSnapshot;
  ErrorText := CurrentError;
  Loaded := HasSnapshot;
  Result := HasSnapshot and (CurrentError = '');
end;

function ServicesRefresh: Boolean;
var
  Fresh: TServicesSnapshot;
  ErrorText: string;
begin
  CurrentSnapshot := Default(TServicesSnapshot);
  CurrentError := '';
  HasSnapshot := False;
  if not Assigned(ReaderProc) then
  begin
    CurrentError := #$FA#$DE#$C9#$D4#$D5#$D7#$C1#$DE' '#$D3#$CC#$D5#$D6#$C2' '#$CE#$C5' '#$D0#$A6#$C4#$CB#$CC#$C0#$DE#$C5#$CE#$CF'.';
    Exit(False);
  end;
  ErrorText := '';
  if not ReaderProc(Fresh, ErrorText) then
  begin
    CurrentError := Copy(ErrorText, 1, 127);
    if CurrentError = '' then
      CurrentError := #$EE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D0#$D2#$CF#$DE#$C9#$D4#$C1#$D4#$C9' '#$D3#$D4#$C1#$CE' '#$D3#$CC#$D5#$D6#$C2'.';
    Exit(False);
  end;
  if (Fresh.Count < 0) or (Fresh.Count > ServicesItemsMax) or
     (Fresh.Total < Fresh.Count) then
  begin
    CurrentError := #$FA#$DE#$C9#$D4#$D5#$D7#$C1#$DE' '#$D0#$CF#$D7#$C5#$D2#$CE#$D5#$D7' '#$CE#$C5#$CB#$CF#$D2#$C5#$CB#$D4#$CE#$C9#$CA' '#$D0#$C5#$D2#$C5#$CC#$A6#$CB' '#$D3#$CC#$D5#$D6#$C2'.';
    Exit(False);
  end;
  CurrentSnapshot := Fresh;
  HasSnapshot := True;
  Result := True;
end;

function ExecuteServicesAction(OwnerContext, ActionIndex: LongInt): Boolean;
var
  Action: TActionSpec;
  Source: TActionSource;
  Error: TActionError;
begin
  Result := False;
  if (OwnerContext <> Me) or
     not AppKronaReadAction(ActionIndex, Action) or
     (Action.Identifier <> ServicesActionRefresh) then
    Exit;
  if not ActionSourceCreate(askService, ServicesSourceId, Source, Error) or
     not ActionSourceEqual(Action.Source, Source) then
    Exit;
  { Нав╕ть помилка транспорту ╓ результатом запиту: Крона ма╓ завершити
    д╕ю, а в╕кно - показати пояснення зам╕сть старого стану. }
  ServicesRefresh;
  Result := True;
end;

function StateText(const Item: TServicesItem): string;
begin
  if Item.Status = 'running' then
    Result := #$D0#$D2#$C1#$C3#$C0#$A4''
  else if Item.Status = 'starting' then
    Result := #$D3#$D4#$C1#$D2#$D4#$D5#$A4''
  else if Item.Status = 'stopping' then
    Result := #$DA#$D5#$D0#$C9#$CE#$D1#$A4#$D4#$D8#$D3#$D1''
  else if Item.Status = 'stopped' then
  begin
    if Item.Failures > 0 then
      Result := #$DA#$C2#$A6#$CA''
    else if Item.OneShot then
      Result := #$D7#$C9#$CB#$CF#$CE#$C1#$CE#$C1''
    else
      Result := #$DA#$D5#$D0#$C9#$CE#$C5#$CE#$C1'';
  end
  else
    Result := #$CE#$C5#$D7#$A6#$C4#$CF#$CD#$CF'';
end;

procedure Draw(var G: TCellGrid);
var
  I, N: LongInt;
  Line, Mark: string;
begin
  GridClear(G);
  GridText(G, 0, 0, #$F3#$CC#$D5#$D6#$C2#$C9' Shepherd - '#$CC#$C9#$DB#$C5' '#$D0#$C5#$D2#$C5#$C7#$CC#$D1#$C4'', 0);
  if not HasSnapshot then
  begin
    if CurrentError = '' then
      GridText(G, 0, 2, #$F3#$D4#$C1#$CE' '#$DD#$C5' '#$CE#$C5' '#$D0#$D2#$CF#$DE#$C9#$D4#$C1#$CE#$CF'.', 0)
    else
    begin
      GridText(G, 0, 2, #$F3#$D4#$C1#$CE' '#$D3#$CC#$D5#$D6#$C2' '#$CE#$C5#$C4#$CF#$D3#$D4#$D5#$D0#$CE#$C9#$CA':', AttrInverse);
      GridText(G, 0, 4, CurrentError, 0);
    end;
    GridText(G, 0, 6, #$EF#$CE#$CF#$D7#$A6#$D4#$D8' '#$D0#$C5#$D2#$C5#$CC#$A6#$CB' '#$DE#$C5#$D2#$C5#$DA' '#$CD#$C5#$CE#$C0' "'#$F3#$CC#$D5#$D6#$C2#$C9'".', 0);
    Exit;
  end;
  if CurrentSnapshot.Count = 0 then
    GridText(G, 0, 2, #$F3#$CC#$D5#$D6#$C2' '#$CE#$C5' '#$DA#$CE#$C1#$CA#$C4#$C5#$CE#$CF'.', 0);
  N := CurrentSnapshot.Count;
  if N > 10 then
    N := 10;
  for I := 0 to N - 1 do
  begin
    if (CurrentSnapshot.Item[I].Status = 'running') then
      Mark := '+ '
    else if (CurrentSnapshot.Item[I].Failures > 0) then
      Mark := '! '
    else
      Mark := '- ';
    Line := Mark + string(CurrentSnapshot.Item[I].Name) + ': ' +
      StateText(CurrentSnapshot.Item[I]);
    if CurrentSnapshot.Item[I].Failures > 0 then
      Line := Line + ' (' + OsIntToStr(CurrentSnapshot.Item[I].Failures) + ')';
    GridText(G, 0, 2 + I, Line, 0);
  end;
  if CurrentSnapshot.Total > N then
    GridText(G, 0, 13, #$FD#$C5' '#$CE#$C5' '#$D0#$CF#$CB#$C1#$DA#$C1#$CE#$CF': ' +
      OsIntToStr(CurrentSnapshot.Total - N), AttrDim);
  GridText(G, 0, 15, #$F5#$D3#$D8#$CF#$C7#$CF': ' + OsIntToStr(CurrentSnapshot.Total) +
    '. '#$E4#$CF#$D3#$D4#$D5#$D0#$CE#$A6' '#$CC#$C9#$DB#$C5' '#$DE#$C9#$D4#$C1#$CE#$CE#$D1' '#$CA' '#$CF#$CE#$CF#$D7#$CC#$C5#$CE#$CE#$D1'.', AttrDim);
end;

function ServicesRegister: LongInt;
var
  Source: TActionSource;
  Spec: TActionSpec;
  Error: TActionError;
begin
  if Me >= 0 then
    Exit(Me);
  Me := AppDefine(#$F3#$CC#$D5#$D6#$C2#$C9'', 58, 17, @Draw);
  if Me < 0 then
    Exit(Me);
  if not ActionSourceCreate(askService, ServicesSourceId, Source, Error) then
    Exit(-1);
  Spec := Default(TActionSpec);
  Spec.Identifier := ServicesActionRefresh;
  Spec.Caption := #$EF#$CE#$CF#$D7#$C9#$D4#$C9' '#$D3#$D4#$C1#$CE' '#$D3#$CC#$D5#$D6#$C2'';
  Spec.Availability := aaEnabled;
  Spec.Group := 'service';
  Spec.Order := 10;
  Spec.Contexts := [acWindow];
  if not AppKronaConnectSource(Source, [Spec], Me,
    @ExecuteServicesAction, Error) then
    Exit(-1);
  if not AppAddSource(Me, Source) then
    Exit(-1);
  if not AppActionBind(Me, ServicesActionRefresh, #$F3#$CC#$D5#$D6#$C2#$C9'', nil) then
    Exit(-1);
  Result := Me;
end;

end.
