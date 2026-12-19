{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ �� ����� ������ �� ��.

  ����� ��Φ����æ� ��� ��������ϧ ��Ǧ�: ���� ����� ���������� -
  ��������� �� ��� ���� ������� �����̦, � �� ��צ����Ѥ ��� �������
  Ц���. ���� Ҧ����� ����������� �� Ħ�, ������ ����æ�� ��� �����
  ������ ��~��Ԧ�.

  ��� צ���צĦ, �� �צ:
    dvAllow         - �����, ��� ������;
    dvNeedsConfirm  - �����, ��� � ����� Ц������������ (���Φ���);
    dvDeny          - �� �����, � ������.

  ���� צ���צ��� ����: ~�������� �����~ � ~���������� �����~ - ������
  �������Φ, ��� ���� � ��� ����������. }

unit vy_drop;

{$mode objfpc}{$H+}

interface

type
  TObjectKind = (okFile, okFolder, okPackage, okProgram, okDevice,
                 okDisk, okTrash);

  TDropVerdict = (dvAllow, dvNeedsConfirm, dvDeny);

{ ������ ��� �����. ����� �� ����� �����˦� � �� ��� �����. }
function DropVerdict(Source, Target: TObjectKind): TDropVerdict;

{ ������� ��������� �����ͦ��� ����� - ��� Ц������ Ц� ��������. }
function DropReason(Source, Target: TObjectKind): string;

{ ������ � ����������� ��������: ���� � Lisa - æ�� Ц��צ�դ���� ����
  ��Ħ, ���� ����� �����Ħ ��������, � �� ���� ���� צ� �������� �� ������.
  ����צ��� ����� צ� ��������צ�ϧ: ������ ~���� Φ~, � ���� ��Ħ ���. }
type
  TDropWhy = (
    dwOk,              { ������ צ�������� ���� }
    dwKindDenied,      { ��� ��� �� ��� ��� �� ������� }
    dwIntoSelf,        { ���� ���� � ���� �� � ����� �������: ����� }
    dwDiskWithOthers,  { ���� ����� �� ������ ����� }
    dwTargetBusy,      { æ�� ����� ��Ц������ ��� ������������ }
    dwNoSpace          { �� æ̦ ����դ ͦ��� }
  );

  TDropContext = record
    SourceCount: LongInt;      { �˦���� ������Ԧ� ������� ����� }
    HasDisk: Boolean;          { ����� ��� � ���� }
    IntoSelfOrDescendant: Boolean;
    TargetBusy: Boolean;
    NeededBlocks: Int64;       { �˦���� ͦ��� ���Ҧ���; 0 ���� ��צ���� }
    FreeBlocks: Int64;         { �˦���� צ����; �������� �� ����� ���� ��� Needed > 0 }
  end;

{ �������� ��� ������ ��������: ��� ����������. }
procedure DropContextInit(out Context: TDropContext);

{ ���� ����� ���������� (dwOk - ��������). }
function DropWhy(Source, Target: TObjectKind;
  const Context: TDropContext): TDropWhy;

{ ��������� Ҧ�����: ��, �� � DropVerdict, ��� dvDeny ��� ����-�˦� �����Φ. }
function DropVerdictIn(Source, Target: TObjectKind;
  const Context: TDropContext): TDropVerdict;

{ ����� ���� ��~���� - ��� ������ � ��� ���Ԧ�. }
function ObjectKindName(K: TObjectKind): string;

implementation

function ObjectKindName(K: TObjectKind): string;
begin
  case K of
    okFile: Result := '����';
    okFolder: Result := '����';
    okPackage: Result := '�����';
    okProgram: Result := '��������';
    okDevice: Result := '�����Ҧ�';
    okDisk: Result := '����';
    okTrash: Result := '�����';
  else
    { ��צ����� ��� �� ����դ�� �����Φ� ������: Ц������ Ц� ��������
      ������ ����� �������, �� ��'��� ��צ�����. }
    Result := '��צ����� ��~���';
  end;
end;

function DropVerdict(Source, Target: TObjectKind): TDropVerdict;
begin
  { �����: ������� �����, ����, ������, ��������. ������ϧ � ����� -
    Φ����: �������� ��̦�� � ����� �� ��� �����, � �����, ���
    ��������� ����� �� ��������, Φ� ���������. }
  if Target = okTrash then
  begin
    case Source of
      okFile, okFolder, okPackage, okProgram: Exit(dvNeedsConfirm);
      else Exit(dvDeny);
    end;
  end;

  { ���� ������� ����� (����������) � ����� (��������). �����Ҧ� ��
    ���� �� �������. }
  if Target = okDisk then
  begin
    case Source of
      okPackage, okFile, okFolder: Exit(dvAllow);
      else Exit(dvDeny);
    end;
  end;

  { �������� צ������� ���� ��� ����. ����� �� �������� - Φ. }
  if Target = okProgram then
  begin
    case Source of
      okFile, okFolder: Exit(dvAllow);
      else Exit(dvDeny);
    end;
  end;

  { ���� ������� ����� � ����. }
  if Target = okFolder then
  begin
    case Source of
      okFile, okFolder: Exit(dvAllow);
      else Exit(dvDeny);
    end;
  end;

  { �� �����Ҧ� �� ������� Φ����: ��̦�� �� ������� �ͦ��. }
  if Target = okDevice then Exit(dvDeny);

  { ����, �����, �������� �� æ�� - �� ��������� Φ����. }
  Result := dvDeny;
end;

procedure DropContextInit(out Context: TDropContext);
begin
  Context.SourceCount := 1;
  Context.HasDisk := False;
  Context.IntoSelfOrDescendant := False;
  Context.TargetBusy := False;
  Context.NeededBlocks := 0;
  Context.FreeBlocks := 0;
end;

function DropWhy(Source, Target: TObjectKind;
  const Context: TDropContext): TDropWhy;
begin
  if DropVerdict(Source, Target) = dvDeny then
    Exit(dwKindDenied);
  if Context.IntoSelfOrDescendant then
    Exit(dwIntoSelf);
  if (Context.SourceCount > 1) and (Context.HasDisk or (Source = okDisk)) then
    Exit(dwDiskWithOthers);
  if Context.TargetBusy then
    Exit(dwTargetBusy);
  { � ����� ~ͦ���~ �� ���Ҧ���: �� צ�������� ���������. }
  if (Target <> okTrash) and (Context.NeededBlocks > 0) and
     (Context.NeededBlocks > Context.FreeBlocks) then
    Exit(dwNoSpace);
  Result := dwOk;
end;

function DropVerdictIn(Source, Target: TObjectKind;
  const Context: TDropContext): TDropVerdict;
begin
  if DropWhy(Source, Target, Context) <> dwOk then
    Exit(dvDeny);
  Result := DropVerdict(Source, Target);
end;

function DropReason(Source, Target: TObjectKind): string;
begin
  case DropVerdict(Source, Target) of
    dvAllow:
      begin
        if (Target = okDisk) and (Source = okPackage) then
          Result := '���������� ����� �� ����'
        else if (Target = okProgram) and (Source = okFile) then
          Result := 'צ������ ���� ���������'
        else
          Result := UTF8String('�������� ') + ObjectKindName(Source) +
            UTF8String(' � ') + ObjectKindName(Target);
      end;
    dvNeedsConfirm:
      Result := UTF8String('�������� ') + ObjectKindName(Source) +
        UTF8String(' - �� ����������');
    dvDeny:
      Result := ObjectKindName(Source) + UTF8String(' �� ����� �������� �� ') +
        ObjectKindName(Target);
  end;
end;

end.
