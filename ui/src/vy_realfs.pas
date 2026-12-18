{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{
  Справжня файлова система для Командера, лише читання (ADR 0015, #948).

  Показу╓ каталоги й файли п╕д заданим коренем. Н╕чого не створю╓, не зм╕ню╓ й
  не видаля╓: MakeDir, Copy, Move ╕ Remove завжди в╕дмовляють, а ReadOnly
  каже Командеру не пропонувати д╕╖. Вм╕ст файл╕в не чита╓ться, лише назви,
  ознака каталогу й розм╕р.

  Символ╕чн╕ посилання не в╕дкриваються як каталоги (щоб не ходити по колу й
  не виходити з кореня), вони показуються як файли. Каталог ╕з понад EntryMax
  записами в╕дда╓ лише перш╕ EntryMax.
}
unit vy_realfs;

{$mode objfpc}{$H+}

interface

uses
  {$IFDEF UNIX}BaseUnix,{$ENDIF}
  vy_os_types, vy_os, vy_fm;

{ Каталог без проходу по посиланнях: lstat, а не stat. Винесено в
  interface, бо це ╓дина перев╕рка, яку самотест може зробити без
  справжнього дерева файл╕в. }
function RealIsDir(const Path: string; Attr: LongInt): Boolean;

type
  TRealFs = class(TFs)
  private
    FTrunc: Boolean;
    FRoot: string;     { без к╕нцевого розд╕льника; порожн╕й рядок це кор╕нь системи }
    function RealPath(const P: string): string;
  public
    constructor Create(const ARoot: string);
    function ReadOnly: Boolean; override;
    function Truncated: Boolean; override;
    function ReadHead(const P: string; Max: LongInt; out Text: string): string; override;
    function List(const Dir: string; out E: TEntryArray): Boolean; override;
    function Exists(const P: string): Boolean; override;
    function IsDir(const P: string): Boolean; override;
    function MakeDir(const P: string): Boolean; override;
    function Copy(const Src, Dst: string): Boolean; override;
    function Move(const Src, Dst: string): Boolean; override;
    function Remove(const P: string): Boolean; override;
  end;

implementation

{ Каталог без проходу по посиланнях. FindFirst у FPC на Linux ╕де за посиланням ╕ в╕дда╓
  посилання на каталог як каталог (перев╕рено), тому тут lstat. }
function RealIsDir(const Path: string; Attr: LongInt): Boolean;
{$IFDEF UNIX}
var
  St: Stat;
begin
  if fpLStat(PChar(Path), St) <> 0 then
    Exit(False);
  Result := fpS_ISDIR(St.st_mode);
end;
{$ELSE}
begin
  Result := (Attr and OS_FA_DIRECTORY) <> 0;
end;
{$ENDIF}

constructor TRealFs.Create(const ARoot: string);
begin
  inherited Create;
  FRoot := ARoot;
  while (Length(FRoot) > 0) and (FRoot[Length(FRoot)] in ['/', '\']) do
    SetLength(FRoot, Length(FRoot) - 1);
end;

function TRealFs.ReadOnly: Boolean;
begin
  Result := True;
end;

function TRealFs.Truncated: Boolean;
begin
  Result := FTrunc;
end;

function TRealFs.RealPath(const P: string): string;
begin
  if P = '/' then
  begin
    if FRoot = '' then Result := '/' else Result := FRoot + '/';
  end
  else
    Result := FRoot + P;
end;

function TRealFs.List(const Dir: string; out E: TEntryArray): Boolean;
var
  SR: TOsSearchRec;
  N: LongInt;
  Base: string;
begin
  SetLength(E, 0);
  FTrunc := False;
  Result := False;
  if Pos('..', Dir) > 0 then
    Exit;
  N := 0;
  Base := RealPath(Dir);
  if Base[Length(Base)] <> '/' then
    Base := Base + '/';      { без цього "sub*" знайшло б сам каталог sub }
  if OsFindFirst(Base + '*', OS_FA_ANY, SR) <> osOk then
  begin
    { каталог без жодного запису або недоступний }
    OsFindClose(SR);
    Result := OsDirExists(RealPath(Dir)) = osOk;
    Exit;
  end;
  Result := True;
  repeat
    if (SR.Name <> '.') and (SR.Name <> '..') and (N >= EntryMax) then
      FTrunc := True
    else if (SR.Name <> '.') and (SR.Name <> '..') then
    begin
      SetLength(E, N + 1);
      E[N].Name := SR.Name;
      { посилання не в╕дкрива╓мо як каталог }
      E[N].IsDir := RealIsDir(Base + SR.Name, SR.Attr);
      if E[N].IsDir then E[N].Size := 0 else E[N].Size := SR.Size;
      Inc(N);
    end;
  until OsFindNext(SR) <> osOk;
  OsFindClose(SR);
end;

function TRealFs.Exists(const P: string): Boolean;
begin
  Result := (Pos('..', P) = 0) and
    ((OsFileExists(RealPath(P)) = osOk) or (OsDirExists(RealPath(P)) = osOk));
end;

function TRealFs.ReadHead(const P: string; Max: LongInt; out Text: string): string;
{$IFDEF UNIX}
var
  St: Stat;
  Fd: cint;
  N: ssize_t;
  Full: string;
begin
  Text := '';
  Result := '';
  if Pos('..', P) > 0 then
    Exit(#$DB#$CC#$D1#$C8' '#$CE#$C5' '#$C4#$CF#$DA#$D7#$CF#$CC#$C5#$CE#$CF'');
  Full := RealPath(P);
  { лише звичайн╕ файли: н╕ посилання, н╕ пристро╖, н╕ канали, н╕ сокети (щоб не зависнути) }
  if fpLStat(PChar(Full), @St) <> 0 then
    Exit(#$CE#$C5#$CD#$C1#$A4' '#$D4#$C1#$CB#$CF#$C7#$CF' '#$C6#$C1#$CA#$CC#$C1'');
  if not fpS_ISREG(St.st_mode) then
    Exit(#$CE#$C5' '#$DA#$D7#$C9#$DE#$C1#$CA#$CE#$C9#$CA' '#$C6#$C1#$CA#$CC', '#$CE#$C5' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4#$D4#$D8#$D3#$D1'');
  Fd := fpOpen(PChar(Full), O_RDONLY or O_NONBLOCK);
  if Fd < 0 then
    Exit(#$CE#$C5#$CD#$C1#$A4' '#$C4#$CF#$D3#$D4#$D5#$D0#$D5'');
  try
    SetLength(Text, Max);
    N := fpRead(Fd, Text[1], Max);
    if N < 0 then
    begin
      Text := '';
      Exit(#$CE#$C5' '#$D7#$C4#$C1#$CC#$CF#$D3#$D1' '#$D0#$D2#$CF#$DE#$C9#$D4#$C1#$D4#$C9'');
    end;
    SetLength(Text, N);
  finally
    fpClose(Fd);
  end;
end;
{$ELSE}
var
  F: TOsFile;
begin
  Text := '';
  Result := '';
  if Pos('..', P) > 0 then
    Exit(#$DB#$CC#$D1#$C8' '#$CE#$C5' '#$C4#$CF#$DA#$D7#$CF#$CC#$C5#$CE#$CF'');
  if OsFileExists(RealPath(P)) <> osOk then
    Exit(#$CE#$C5' '#$DA#$D7#$C9#$DE#$C1#$CA#$CE#$C9#$CA' '#$C6#$C1#$CA#$CC', '#$CE#$C5' '#$D0#$CF#$CB#$C1#$DA#$D5#$A4#$D4#$D8#$D3#$D1'');
  { ReadUpTo, а не ReadAll ╕з обр╕занням: ReadHead показу╓ лише
    початок, ╕ для великого файла ReadAll вид╕лив би його весь. }
  
  try
    OsFileInit(F);
    if OsFileOpen(F, RealPath(P)) <> osOk then
    begin
      Text := '';
      Exit(#$CE#$C5#$CD#$C1#$A4' '#$C4#$CF#$D3#$D4#$D5#$D0#$D5'');
    end;
    if OsFileReadUpTo(F, Max, Text) <> osOk then
    begin
      Text := '';
      Result := #$CE#$C5#$CD#$C1#$A4' '#$C4#$CF#$D3#$D4#$D5#$D0#$D5'';
    end;
  finally
    
  end;
end;
{$ENDIF}

function TRealFs.IsDir(const P: string): Boolean;
begin
  Result := (Pos('..', P) = 0) and RealIsDir(RealPath(P), OS_FA_DIRECTORY)
    and (OsDirExists(RealPath(P)) = osOk);
end;

function TRealFs.MakeDir(const P: string): Boolean;
begin
  Result := False;
end;

function TRealFs.Copy(const Src, Dst: string): Boolean;
begin
  Result := False;
end;

function TRealFs.Move(const Src, Dst: string): Boolean;
begin
  Result := False;
end;

function TRealFs.Remove(const P: string): Boolean;
begin
  Result := False;
end;

end.
