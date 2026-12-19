{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  ����� ����� �����. ���� �� ���դ �������: ����� Ħ� - �������� ���������
  ������. �������� ��������� Shepherd ����������� � vy_services_host.
}
unit vy_services_app;

{$mode objfpc}{$H+}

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
    CurrentError := '�������� ����� �� Ц��������.';
    Exit(False);
  end;
  ErrorText := '';
  if not ReaderProc(Fresh, ErrorText) then
  begin
    CurrentError := Copy(ErrorText, 1, 127);
    if CurrentError = '' then
      CurrentError := '�� ������� ��������� ���� �����.';
    Exit(False);
  end;
  if (Fresh.Count < 0) or (Fresh.Count > ServicesItemsMax) or
     (Fresh.Total < Fresh.Count) then
  begin
    CurrentError := '�������� �������� ����������� ����̦� �����.';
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
  { ��צ�� ������� ���������� � ����������� ������: ����� ��� ���������
    Ħ�, � צ��� - �������� ��������� ��ͦ��� ������� �����. }
  ServicesRefresh;
  Result := True;
end;

function StateText(const Item: TServicesItem): string;
begin
  if Item.Status = 'running' then
    Result := '������'
  else if Item.Status = 'starting' then
    Result := '�����դ'
  else if Item.Status = 'stopping' then
    Result := '�����Ѥ����'
  else if Item.Status = 'stopped' then
  begin
    if Item.Failures > 0 then
      Result := '�¦�'
    else if Item.OneShot then
      Result := '��������'
    else
      Result := '��������';
  end
  else
    Result := '��צ����';
end;

procedure Draw(var G: TCellGrid);
var
  I, N: LongInt;
  Line, Mark: string;
begin
  GridClear(G);
  GridText(G, 0, 0, '������ Shepherd - ���� ��������', 0);
  if not HasSnapshot then
  begin
    if CurrentError = '' then
      GridText(G, 0, 2, '���� �� �� ���������.', 0)
    else
    begin
      GridText(G, 0, 2, '���� ����� �����������:', AttrInverse);
      GridText(G, 0, 4, CurrentError, 0);
    end;
    GridText(G, 0, 6, '���צ�� ����̦� ����� ���� ~������~.', 0);
    Exit;
  end;
  if CurrentSnapshot.Count = 0 then
    GridText(G, 0, 2, '����� �� ��������.', 0);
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
    GridText(G, 0, 13, '�� �� ��������: ' +
      OsIntToStr(CurrentSnapshot.Total - N), AttrDim);
  GridText(G, 0, 15, '������: ' + OsIntToStr(CurrentSnapshot.Total) +
    '. ������Φ ���� ������� � ���������.', AttrDim);
end;

function ServicesRegister: LongInt;
var
  Source: TActionSource;
  Spec: TActionSpec;
  Error: TActionError;
begin
  if Me >= 0 then
    Exit(Me);
  Me := AppDefine('������', 58, 17, @Draw);
  if Me < 0 then
    Exit(Me);
  if not ActionSourceCreate(askService, ServicesSourceId, Source, Error) then
    Exit(-1);
  Spec := Default(TActionSpec);
  Spec.Identifier := ServicesActionRefresh;
  Spec.Caption := '������� ���� �����';
  Spec.Availability := aaEnabled;
  Spec.Group := 'service';
  Spec.Order := 10;
  Spec.Contexts := [acWindow];
  if not AppKronaConnectSource(Source, [Spec], Me,
    @ExecuteServicesAction, Error) then
    Exit(-1);
  if not AppAddSource(Me, Source) then
    Exit(-1);
  if not AppActionBind(Me, ServicesActionRefresh, '������', nil) then
    Exit(-1);
  Result := Me;
end;

end.
