{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  �Ц��Φ ���� ���� vy_os.

  ������� �Φ� ����, �� ������ ������� ����: vy_os ������
  vy_os_host, � vy_os_host ��� �� ������� vy_os ������ TOsResult.
  FPC ���ϧ ���̦ �� �������. ��� ���� ���, � ���̦ �����.
}

unit vy_os_types;

{$mode objfpc}{$H+}

interface

type
  { ����, � �� �������: � ��Ҧ �����˦� �����. ����æ� �������� ���,
    � ���� צ� � �������� ���������. }
  TOsResult = (osOk, osNotFound, osNotSupported, osFailed);

  { ����� ������ � ��æ. Handle - ���������� ��� ����, ��� �����:
    ������� ���̦��æ� ����� ���� ������ ����� �����, ������ - ����.
    �������� ������ ���� Name � Φ���� �� �������� ���������. }
const
  { �������� �¦������� � faDirectory � FPC: ���� �� ����� ������� �
    ��Ҧ, �� ���� � SysUtils, ��� ¦� ��� �����, � ABI ��� �� ���. }
  OS_FA_DIRECTORY = $00000010;

  { �� ����, �� faAnyFile: �Ӧ ¦��, ����� ��� Ʀ�����. �������� 0
    ������� ~���� ������Φ~, � ��Ħ �������� �������Φ ������ - ����
    �� ����� ���� ���� ��������ϧ ��. }
  OS_FA_ANY = $0000003F;

  { ���Ħ����� �����. � SysUtils �� PathDelim, � �� Linux צ� '/'.
    ������ ��ϧ� ��'��, �� ����� SysUtils ������ ������ �������
    ���������, � ��������� '/' �� ������ ���� - Ǧ��� �� ���������
    ���������. }
  OS_PATH_DELIM = '/';

type
  { ������� ����. ���� �� ��� Φ Now, Φ DecodeTime - ���� ����� RTC �
    Ц������Ѥ ���� �צ� �����. ���� ����� nil � ���� ��������� ���. }
  TOsClockHook = function(out Y, Mo, D, H, Mi, S: LongInt): Boolean;

  { ����� ����� Index (� ����) ��� ������� ��� צ��� ~�������~. ���� ����� nil; ���� Ц������Ѥ ��, ��
    �����Ħ ������ (K6). False ������� ~Φ���� �������~: צ��� ����� �� �����դ. }
  TOsStorageHook = function(Index: LongInt; out Line: string): Boolean;

  { ���� ������ ����� (512 ���Ԧ�). }
  TOsSector = array[0..511] of Byte;

  { ���� ����� Index (� ����) ��� צ��� ~�����~: ����� � ˦��˦��� ��������� �����Ҧ�. False �������
    ~������ ����� ����~. ���� ����� nil; ���� Ц������Ѥ ���� �����, �˦ ������ ����� K6 � VM. }
  TOsDiskInfoHook = function(Index: LongInt; out Name: string; out Sectors: QWord): Boolean;
  { ������� ������ �������. ���� �������: ������ � ����� ��Ҧ ����. �������� OsDiskOk ��� ��� �������. }
  TOsDiskReadHook = function(Index: LongInt; Lba: QWord; var Data: TOsSector): LongInt;

type
  TOsSearchRec = record
    Name: string;
    Size: Int64;
    Attr: LongInt;
    Handle: PtrInt;
  end;

implementation

end.
