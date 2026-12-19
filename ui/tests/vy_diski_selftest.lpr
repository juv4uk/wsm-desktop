{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ ����� ~�����~: �������� ������� �� Ц�������� ������. ����צ�Ѥ ��Ǧ�� (vy_disk_view), ��� ��
  (vy_os) � ���� �������� ������� (vy_diski): ����, ���צۦ, ���������. ����� ���� Ц�����Φ
  ����, � �� ������Φ �����. }
program vy_diski_selftest;

{$mode objfpc}{$H+}


uses
  cwstring, SysUtils, Classes, vy_region, vy_frame, vy_cells, vy_events, vy_cmd, vy_core,
  vy_wm, vy_scene, vy_app, vy_actions, vy_os, vy_os_types, vy_disk_view,
  vy_diski, vy_out;

const
  Sectors0 = 3;
  Sectors1 = 40;

var
  Wm: TWm;
  F: TFrame;
  Reg: TCmdRegistry;
  Dmg: TRegion;
  Checks, Fails: LongInt;
  Calls: LongInt;
  LastIndex: LongInt;
  LastLba: QWord;
  FailLba: QWord = QWord(-1);   { ������ ����� 1, �� ����� ������� ~��ϧ��~ }
  HookCount: LongInt = 2;

procedure Check(const Name: string; Cond: Boolean);
begin
  Inc(Checks);
  if not Cond then
  begin
    Inc(Fails);
    WriteLn('FAIL ', Name);
  end;
end;

function Info(Index: LongInt; out Name: string; out Sectors: QWord): Boolean;
begin
  Name := '';
  Sectors := 0;
  Result := (Index >= 0) and (Index < HookCount);
  if not Result then
    Exit;
  if Index = 0 then
  begin
    Name := 'VirtIO 00:03.0';
    Sectors := Sectors0;
  end
  else
  begin
    Name := 'NVMe 00:04.0';
    Sectors := Sectors1;
  end;
end;

function ReadHook(Index: LongInt; Lba: QWord; var Data: TOsSector): LongInt;
var
  I: LongInt;
begin
  Inc(Calls);
  LastIndex := Index;
  LastLba := Lba;
  if (Index = 1) and (Lba = FailLba) then
    Exit(OsDiskFail);
  for I := 0 to 511 do
    Data[I] := Byte((Lba * 7 + QWord(I) + QWord(Index) * 100) and $FF);
  { �����, ��� ���� �� ������: ASCII � ������ ������. }
  if Lba = 0 then
  begin
    Data[0] := Ord('W'); Data[1] := Ord('S'); Data[2] := Ord('M'); Data[3] := Ord('B');
  end;
  Result := OsDiskOk;
end;

procedure Send(const E: TEvent);
begin
  CoreHandle(Wm, Reg, E, Dmg);
end;

function MenuCmd(const Text: string): LongInt;
var
  M, I, A: LongInt;
begin
  Result := -100;
  A := ActiveApp(Wm);
  for M := 0 to 9 do
    for I := 0 to Wm.Apps[A].MenuCount[M] - 1 do
      if Wm.Apps[A].MenuItems[M, I].Text = Text then
        Exit(Wm.Apps[A].MenuItems[M, I].Cmd);
end;

{ �� �¦������� ��� ����� ���������. }
function SameFile(const A, B: string): Boolean;
var
  FA, FB: TFileStream;
  BufA, BufB: array[0..4095] of Byte;
  NA, NB: LongInt;
begin
  Result := False;
  if (not FileExists(A)) or (not FileExists(B)) then
    Exit;
  FA := TFileStream.Create(A, fmOpenRead or fmShareDenyNone);
  FB := TFileStream.Create(B, fmOpenRead or fmShareDenyNone);
  try
    if FA.Size <> FB.Size then
      Exit;
    repeat
      NA := FA.Read(BufA, SizeOf(BufA));
      NB := FB.Read(BufB, SizeOf(BufB));
      if (NA <> NB) or ((NA > 0) and (not CompareMem(@BufA, @BufB, NA))) then
        Exit;
    until NA = 0;
    Result := True;
  finally
    FA.Free;
    FB.Free;
  end;
end;

procedure Dump;
var
  R: LongInt;
begin
  for R := 0 to DiskViewRows - 1 do
    WriteLn('  ', R:2, ' ', DiskViewLine(R));
end;

var
  Data: TOsSector;
  P, I: LongInt;
  Action: TActionSpec;
  Name: string;
  N: QWord;
  Line: string;
begin
  { --- ��� ��˦�: Φ���� �� �����դ���� --- }
  Check('��� ��˦� ���˦� ����', (OsDiskCount = 0) and (not OsDiskInfo(0, Name, N)));
  FillChar(Data, SizeOf(Data), $AA);
  Check('��� ��˦� ������� צ�����Ѥ ����� ~��������~', OsDiskRead(0, 0, Data) = OsDiskOff);
  Check('צ����� �� ����� ����� ���Ԧ�', Data[0] = 0);
  DiskViewReset;
  Check('��� ���˦� צ��� ������� �������',
    (DiskViewLine(0) = '���˦� ��� ������� ����') and (not DiskViewHasDisk));
  Check('��� ���˦� ����� ���˦� ���Ԧ�', DiskViewLine(DiskViewFirstByteRow) = '');
  DiskViewNextDisk;
  DiskViewMoveSector(5);
  DiskViewLast;
  Check('��� ���˦� Ħ� Φ���� �� �������', DiskViewSectorNumber = 0);

  { --- ��� �� � ������ --- }
  OsSetDiskHooks(@Info, @ReadHook);
  Check('� ��� �����', OsDiskCount = 2);
  Check('���� ˦�����Ԧ: 9-� ���� �� ���������', not OsDiskInfo(OsDiskMax, Name, N));
  Calls := 0;
  Check('������ �� ������ �� �������� �� ����',
    (OsDiskRead(0, Sectors0, Data) = OsDiskRange) and (Calls = 0));
  Check('צ�''����� ������ � ������ ����', (OsDiskRead(-1, 0, Data) = OsDiskNone) and
    (OsDiskRead(2, 0, Data) = OsDiskNone) and (Calls = 0));
  Check('������� ���������', (OsDiskRead(1, 2, Data) = OsDiskOk) and (Calls = 1) and
    (LastIndex = 1) and (LastLba = 2) and (Data[0] = Byte((2 * 7 + 100) and $FF)));
  FailLba := 5;
  Check('�¦� ��������: ��� � �����צ �����',
    (OsDiskRead(1, 5, Data) = OsDiskFail) and (Data[0] = 0) and (Data[511] = 0));
  FailLba := QWord(-1);

  { --- �������� --- }
  DiskViewReset;
  Check('������ ����, ������ 0', (DiskViewDiskIndex = 0) and (DiskViewSectorNumber = 0) and
    (DiskViewHalfIndex = 0) and DiskViewIsFirst);
  Check('�����', DiskViewLine(0) = '���� 1 � 2: VirtIO 00:03.0');
  Check('������ � ��֦ ���Ԧ�', DiskViewLine(1) = '������ 0 � 3, ����� 0000-00FF');
  Line := DiskViewLine(DiskViewFirstByteRow);
  Check('������ ����� ���Ԧ�: ����, hex � ASCII',
    (Copy(Line, 1, 18) = '0000: 57 53 4D 42 ') and (Copy(Line, 55, 6) = '|WSMB.'));
  Check('������� ����� ���Ԧ� � ����� צ���', Length(Line) = 72);
  Check('�Ӧ ����� �� ���ۦ �� צ���', True);
  for I := 0 to DiskViewRows - 1 do
    if Length(DiskViewLine(I)) > DiskViewCols * 2 then   { UTF-8: �� ���� ���Ԧ� �� ̦���� }
      Check('����� ' + IntToStr(I) + ' �������', False);
  Check('�����Φ� ����� ���Ԧ� ����������� ڦ ����� 00F0',
    Copy(DiskViewLine(DiskViewFirstByteRow + 15), 1, 5) = '00F0:');
  DiskViewToggleHalf;
  Check('����� ��������: ����� 0100-01FF',
    (DiskViewLine(1) = '������ 0 � 3, ����� 0100-01FF') and
    (Copy(DiskViewLine(DiskViewFirstByteRow), 1, 5) = '0100:'));
  Calls := 0;
  DiskViewToggleHalf;
  Check('����������� �������� �� ����� ����', Calls = 0);

  { --- ��� --- }
  DiskViewMoveSector(1);
  Check('������ +1', DiskViewSectorNumber = 1);
  DiskViewMoveSector(100);
  Check('����� ˦����: ��ϧ�� �� ����������', DiskViewSectorNumber = Sectors0 - 1);
  DiskViewMoveSector(-100);
  Check('����� �������: ��ϧ�� �� ��̦', DiskViewSectorNumber = 0);
  DiskViewLast;
  Check('�����Φ� ������', DiskViewSectorNumber = Sectors0 - 1);
  DiskViewFirst;
  Check('������ 0', DiskViewSectorNumber = 0);
  DiskViewStepDown;
  Check('����: ����� �������� ���� � �������',
    (DiskViewSectorNumber = 0) and (DiskViewHalfIndex = 1));
  DiskViewStepDown;
  Check('���� �� ���: ��������� ������, ����� ��������',
    (DiskViewSectorNumber = 1) and (DiskViewHalfIndex = 0));
  DiskViewStepUp;
  Check('�����: �������Φ� ������, ����� ��������',
    (DiskViewSectorNumber = 0) and (DiskViewHalfIndex = 1));
  DiskViewLast;
  DiskViewStepDown;
  DiskViewStepDown;
  Check('���� �� ���������� �����Ҧ ��̦ �� ���',
    (DiskViewSectorNumber = Sectors0 - 1) and (DiskViewHalfIndex = 1) and DiskViewIsLast);
  DiskViewFirst;
  DiskViewStepUp;
  Check('����� �� ��̦ ��̦ �� ���', DiskViewIsFirst);

  { --- �צ� ������ --- }
  DiskViewDigit(2);
  Check('����� �����', DiskViewLine(2) = '������� �� �������: 2_');
  DiskViewEnter;
  Check('Enter ����������', DiskViewSectorNumber = 2);
  DiskViewDigit(9); DiskViewDigit(9);
  DiskViewEnter;
  Check('������ �� ������: ���������, � �������',
    (DiskViewSectorNumber = 2) and (DiskViewStatus = OsDiskRange) and
    (DiskViewLine(3) = '������ �� ������ �����'));
  Check('Ц��� צ����� �����Φ ����� ��������� �� ����Φ',
    Copy(DiskViewLine(DiskViewFirstByteRow), 1, 6) = '0000: ');
  DiskViewToggleHalf;
  Check('���ͦ��� ������, ���� ������ ��������� ��̦', DiskViewLine(3) = '');
  DiskViewToggleHalf;
  DiskViewDigit(1);
  DiskViewBackspace;
  DiskViewBackspace;
  Check('Backspace �� ���������� �� �����', DiskViewLine(2) = '����� � Enter: ������� �� �������');
  DiskViewDigit(1);
  DiskViewClearInput;
  Check('Esc ������� �צ�', DiskViewLine(2) = '����� � Enter: ������� �� �������');
  for I := 1 to 30 do
    DiskViewDigit(7);
  Line := DiskViewLine(2);
  Check('������� ����� �������� 18 �������', Copy(Line, Length(Line) - 19, 20) = ' 777777777777777777_');
  DiskViewEnter;
  Check('���������� ����� �� �������, � �� ����������', DiskViewStatus = OsDiskRange);
  DiskViewDigit(0); DiskViewDigit(0); DiskViewDigit(1);
  DiskViewEnter;
  Check('����ަ ��̦', DiskViewSectorNumber = 1);

  { --- ����� --- }
  DiskViewNextDisk;
  Check('��������� ����, ������ 0', (DiskViewDiskIndex = 1) and (DiskViewSectorNumber = 0) and
    (DiskViewLine(0) = '���� 2 � 2: NVMe 00:04.0'));
  DiskViewNextDisk;
  Check('Ц��� ���������� ����� ������', DiskViewDiskIndex = 0);
  DiskViewNextDisk;
  DiskViewMoveSector(1000);
  Check('�� ����� 2 �����Φ� ������ 39', DiskViewSectorNumber = Sectors1 - 1);

  { --- �¦� �������: ���Ԧ� ����, � ������� --- }
  FailLba := 5;
  DiskViewFirst;
  DiskViewMoveSector(5);
  Check('�¦�: ������� � ����� 3', DiskViewLine(3) = '���� �� ����������; ���Ԧ� ����');
  Check('�¦�: ���˦� ���Ԧ� ����', DiskViewLine(DiskViewFirstByteRow) = '');
  FailLba := QWord(-1);
  DiskViewReload;
  Check('~��������� �����~ �Φ��� �������', (DiskViewStatus = OsDiskOk) and
    (DiskViewLine(DiskViewFirstByteRow) <> ''));

  { --- ��¦� ���˦� �ͦ�����: ���� �� ��������� �����Ҧ��� --- }
  OsSetDiskHooks(nil, nil);
  DiskViewRefresh;
  Check('��� ��˦� Ц��� ��˦�: ���˦� ����', not DiskViewHasDisk);
  HookCount := 1;
  OsSetDiskHooks(@Info, @ReadHook);
  DiskViewRefresh;
  Check('����� �''�������: ���� �� ����',
    DiskViewHasDisk and (DiskViewDiskIndex = 0) and (DiskViewSectorNumber = 0));
  HookCount := 2;

  { --- �������� ������� --- }
  RegInit(Reg);
  RegisterStandard(Reg);
  BuildStartDesktop(Wm, F);
  P := DiskiRegister;
  Check('�������� ���Ť�������� ���� ���', (P >= AppFirstUser) and (DiskiRegister = P));
  Check('����� ������� � ���� �����', MenuCmd('�����...') = CmdLaunch + (P - AppFirstUser));
  AppOpen(Wm, P, Dmg);
  Check('� צ��� � ������ ����', (WmFindApp(Wm, P) >= 0) and (ActiveApp(Wm) = P) and
    (MenuCmd('��������� ����') <> -100) and (MenuCmd('������ 0') <> -100) and
    (MenuCmd('��������� ������ �����') <> -100));
  I := AppActionFind(P, 'disk.reload');
  Check('������� ������� �������� �������� block.disks',
    (I >= 0) and AppActionAt(P, I, Action) and
    (Action.Source.Kind = askDevice) and
    (Action.Source.Identifier = 'block.disks'));
  Check('~������ 0~ �������� �� ��������� �����Ҧ', MenuCmd('������ 0') = MiDisabled);
  Check('~�������Φ� ������~ �������� �� ��̦', MenuCmd('�������Φ� ������') = MiDisabled);
  Send(MakeKey(kRight, 0));
  Send(MakeKey(kRight, 0));
  Check('���צ�� ������ ����� ������Φ �������', DiskViewSectorNumber = 2);
  Check('���� ��������: ~��������� ������~ �� ��������� �� ������Φ', MenuCmd('��������� ������') <> MiDisabled);
  Send(MakeKey(kEnd, 0));
  Check('End: �����Φ� ������', DiskViewSectorNumber = Sectors0 - 1);
  Send(MakeKey(kHome, 0));
  Send(MakeKey(kTab, 0));
  Check('Tab: ������ ����', DiskViewDiskIndex = 1);
  Send(MakeKey(Ord('1'), 0));
  Send(MakeKey(Ord('7'), 0));
  Send(MakeKey(kEnter, 0));
  Check('����� � Enter: ������ 17', DiskViewSectorNumber = 17);
  Send(MakeKey(kEsc, 0));
  Send(MakeKey(Ord('x'), 0));
  Check('��֦ ���צۦ �� �ͦ����� ����', DiskViewSectorNumber = 17);
  Send(MakeKey(Ord('5'), modCtrl));
  Check('����� � Ctrl �� ���������', DiskViewLine(2) = '����� � Enter: ������� �� �������');
  WmPostAppCmd(Wm, P, CmdAppBase + 0);
  Send(MakeKey(kLayout, 0));
  Send(MakeMouse(evMouseMove, 5, 200));
  Check('������� ���� ~��������� ����~ �����դ����', DiskViewDiskIndex = 0);
  Calls := 0;
  WmPostAppCmd(Wm, P, CmdAppBase + I);
  Send(MakeKey(kLayout, 0));
  Send(MakeMouse(evMouseMove, 5, 200));
  Check('������� ������� ��� �� ��������� ��������',
    (Calls = 1) and (LastIndex = DiskViewDiskIndex) and
    (LastLba = DiskViewSectorNumber));
  { --frame ���� �����դ ���� צ���; --check ���� �צ�Ѥ ���� �� ��������� (������ ui/expected/diski-window.pbm). }
  if (ParamCount >= 2) and (ParamStr(1) = '--frame') then
  begin
    WmPaintAll(Wm, F);
    Check('�Φ��� ��������', WritePbm(F, ParamStr(2)) = '');
  end;
  if (ParamCount >= 2) and (ParamStr(1) = '--check') then
  begin
    WmPaintAll(Wm, F);
    Check('���� �������� ��� �צ���', WritePbm(F, ParamStr(2) + '.now') = '');
    Check('���� �¦������� � ��������', SameFile(ParamStr(2), ParamStr(2) + '.now'));
    DeleteFile(ParamStr(2) + '.now');
  end;

  N := DiskViewSectorNumber;
  WmCloseTop(Wm, Dmg);
  Send(MakeKey(kRight, 0));
  Check('Ц��� �������� ���צۦ �� ��������', DiskViewSectorNumber = N);

  if Fails = 0 then
  begin
    WriteLn('checks=', Checks, ' failures=0');
    WriteLn('VY_DISKI_SELFTEST_OK');
  end
  else
  begin
    WriteLn('checks=', Checks, ' failures=', Fails);
    Halt(1);
  end;
end.
