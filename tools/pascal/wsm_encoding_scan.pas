program wsm_encoding_scan;
{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{$mode fpc}{$H+}{$CODEPAGE UTF8}
uses SysUtils, Classes;
type TByteMap=array[0..255] of LongInt; TCodePoints=array of LongInt;
var KoiMap:TByteMap; Wrong:TCodePoints;
    Scanned,Skipped,Unscannable,RawKoi,BadFiles,BadLines:LongInt;
function Cyrillic(C:LongInt):Boolean;
begin Cyrillic:=(C>=$0400) and (C<=$052F); end;
function NextUtf8(const S:RawByteString; var P:SizeInt; var C:LongInt):Boolean;
var B1,B2,B3,B4,N:LongInt;
begin
 NextUtf8:=False; C:=0; if P>Length(S) then Exit; B1:=Ord(S[P]);
 if B1<$80 then begin C:=B1; Inc(P); Exit(True); end;
 if (B1>=$C2) and (B1<=$DF) then begin N:=1; C:=B1 and $1F; end
 else if (B1>=$E0) and (B1<=$EF) then begin N:=2; C:=B1 and $0F; end
 else if (B1>=$F0) and (B1<=$F4) then begin N:=3; C:=B1 and $07; end else Exit;
 if P+N>Length(S) then Exit;
 B2:=Ord(S[P+1]); if (B2<$80) or (B2>$BF) then Exit;
 C:=(C shl 6) or (B2 and $3F);
 if N>=2 then begin B3:=Ord(S[P+2]); if (B3<$80) or (B3>$BF) then Exit; C:=(C shl 6) or (B3 and $3F); end;
 if N=3 then begin B4:=Ord(S[P+3]); if (B4<$80) or (B4>$BF) then Exit; C:=(C shl 6) or (B4 and $3F); end;
 if ((N=2) and (C<$800)) or ((N=3) and (C<$10000)) or
    ((C>=$D800) and (C<=$DFFF)) or (C>$10FFFF) then Exit;
 Inc(P,N+1); NextUtf8:=True;
end;
function ValidUtf8(const S:RawByteString):Boolean;
var P:SizeInt; C:LongInt;
begin P:=1; while P<=Length(S) do if not NextUtf8(S,P,C) then Exit(False); ValidUtf8:=True; end;
function WrongGlyph(C:LongInt):Boolean;
var I:LongInt;
begin for I:=0 to High(Wrong) do if Wrong[I]=C then Exit(True); WrongGlyph:=False; end;

function CodePageByte(C, CodePage: LongInt; var B: Byte): Boolean;
begin
  CodePageByte := True;
  if C < $80 then
  begin
    B := C;
    Exit;
  end;

  if CodePage = 1252 then
  begin
    if (C >= $A0) and (C <= $FF) then
    begin
      B := C;
      Exit;
    end;
    case C of
      $20AC: B := $80;
      $201A: B := $82;
      $0192: B := $83;
      $201E: B := $84;
      $2026: B := $85;
      $2020: B := $86;
      $2021: B := $87;
      $02C6: B := $88;
      $2030: B := $89;
      $0160: B := $8A;
      $2039: B := $8B;
      $0152: B := $8C;
      $017D: B := $8E;
      $2018: B := $91;
      $2019: B := $92;
      $201C: B := $93;
      $201D: B := $94;
      $2022: B := $95;
      $2013: B := $96;
      $2014: B := $97;
      $02DC: B := $98;
      $2122: B := $99;
      $0161: B := $9A;
      $203A: B := $9B;
      $0153: B := $9C;
      $017E: B := $9E;
      $0178: B := $9F;
    else
      CodePageByte := False;
    end;
    Exit;
  end;

  if CodePage = 1251 then
  begin
    if (C >= $0410) and (C <= $042F) then
    begin
      B := C - $0410 + $C0;
      Exit;
    end;
    if (C >= $0430) and (C <= $044F) then
    begin
      B := C - $0430 + $E0;
      Exit;
    end;
    case C of
      $0402: B := $80;
      $0403: B := $81;
      $201A: B := $82;
      $0453: B := $83;
      $201E: B := $84;
      $2026: B := $85;
      $2020: B := $86;
      $2021: B := $87;
      $20AC: B := $88;
      $2030: B := $89;
      $0409: B := $8A;
      $2039: B := $8B;
      $040A: B := $8C;
      $040C: B := $8D;
      $040B: B := $8E;
      $040F: B := $8F;
      $0452: B := $90;
      $2018: B := $91;
      $2019: B := $92;
      $201C: B := $93;
      $201D: B := $94;
      $2022: B := $95;
      $2013: B := $96;
      $2014: B := $97;
      $2122: B := $99;
      $0459: B := $9A;
      $203A: B := $9B;
      $045A: B := $9C;
      $045C: B := $9D;
      $045B: B := $9E;
      $045F: B := $9F;
      $00A0: B := $A0;
      $040E: B := $A1;
      $045E: B := $A2;
      $0408: B := $A3;
      $00A4: B := $A4;
      $0490: B := $A5;
      $00A6: B := $A6;
      $00A7: B := $A7;
      $0401: B := $A8;
      $00A9: B := $A9;
      $0404: B := $AA;
      $00AB: B := $AB;
      $00AC: B := $AC;
      $00AD: B := $AD;
      $00AE: B := $AE;
      $0407: B := $AF;
      $00B0..$00B1: B := C - $00B0 + $B0;
      $0406: B := $B2;
      $0456: B := $B3;
      $0491: B := $B4;
      $00B5..$00B7: B := C - $00B5 + $B5;
      $0451: B := $B8;
      $2116: B := $B9;
      $0454: B := $BA;
      $00BB: B := $BB;
      $0458: B := $BC;
      $0405: B := $BD;
      $0455: B := $BE;
      $0457: B := $BF;
    else
      CodePageByte := False;
    end;
    Exit;
  end;

  CodePageByte := False;
end;

function TryRecoverAsCodePage(const S: RawByteString; CodePage: LongInt;
  var Recovered: RawByteString; var RecoveredCyrillic: LongInt): Boolean;
var
  P, OutLength: SizeInt;
  C: LongInt;
  B: Byte;
begin
  TryRecoverAsCodePage := False;
  Recovered := '';
  RecoveredCyrillic := 0;
  SetLength(Recovered, Length(S));
  P := 1;
  OutLength := 0;
  while P <= Length(S) do
  begin
    if not NextUtf8(S, P, C) then
      Exit;
    if not CodePageByte(C, CodePage, B) then
      Exit;
    Inc(OutLength);
    Recovered[OutLength] := AnsiChar(B);
  end;
  SetLength(Recovered, OutLength);
  if not ValidUtf8(Recovered) then
    Exit;

  P := 1;
  while P <= Length(Recovered) do
  begin
    if not NextUtf8(Recovered, P, C) then
      Exit;
    if Cyrillic(C) then
      Inc(RecoveredCyrillic);
  end;
  TryRecoverAsCodePage := True;
end;
procedure Issue(const Kind,Path:string; LineNo:LongInt);
begin WriteLn('ENCODING_SCAN_FAIL: ',Kind,' ',Path,':',LineNo); Inc(BadLines); end;
function HasQuestionMarkPlaceholder(const S:RawByteString):Boolean;
var I,RunLength:SizeInt;
begin
 HasQuestionMarkPlaceholder:=False;
 RunLength:=0;
 for I:=1 to Length(S) do
  if S[I]='?' then begin
   Inc(RunLength);
   if RunLength>=8 then begin HasQuestionMarkPlaceholder:=True; Exit; end;
  end
  else RunLength:=0;
end;
function PseudoGraphicLike(C:LongInt):Boolean;
begin
 PseudoGraphicLike:=((C>=$2500) and (C<=$259F)) or (C=$00B7);
end;
function HasInterleavedPseudoGraphicMojibake(const S:RawByteString):Boolean;
var P,NextP:SizeInt; C,PreviousC,CyrCount,PseudoCount,Alternations:LongInt;
    HavePrevious:Boolean;
begin
 HasInterleavedPseudoGraphicMojibake:=False;
 P:=1; HavePrevious:=False; PreviousC:=0;
 CyrCount:=0; PseudoCount:=0; Alternations:=0;
 while P<=Length(S) do begin
  NextP:=P;
  if not NextUtf8(S,NextP,C) then Exit;
  if Cyrillic(C) then Inc(CyrCount);
  if PseudoGraphicLike(C) then Inc(PseudoCount);
  if HavePrevious and
     ((Cyrillic(PreviousC) and PseudoGraphicLike(C)) or
      (PseudoGraphicLike(PreviousC) and Cyrillic(C))) then
   Inc(Alternations);
  PreviousC:=C; HavePrevious:=True; P:=NextP;
 end;
 HasInterleavedPseudoGraphicMojibake:=(CyrCount>=8) and (PseudoCount>=6) and (Alternations>=10);
end;
procedure CheckUtf8Line(const Path:string; LineNo:LongInt; const S:RawByteString);
var P:SizeInt; C,LatinCount,MappedCyr,OriginalCyr,RecoveredCyr:LongInt; Rep,WrongFound,Reported:Boolean; Recovered:RawByteString;
begin
 P:=1; LatinCount:=0; MappedCyr:=0; OriginalCyr:=0; Rep:=False; WrongFound:=False;
 while P<=Length(S) do begin
  if not NextUtf8(S,P,C) then Exit;
  if C=$FFFD then Rep:=True;
  if WrongGlyph(C) then WrongFound:=True;
  if Cyrillic(C) then Inc(OriginalCyr);
  if (C>=$C0) and (C<=$FF) then begin Inc(LatinCount); if Cyrillic(KoiMap[C]) then Inc(MappedCyr); end;
 end;
 Reported:=False;
 if Rep then begin Issue('UNICODE_REPLACEMENT_CHARACTER',Path,LineNo); Reported:=True; end;
 if WrongFound then begin Issue('KOI8U_PSEUDOGRAPHIC_SUBSTITUTE',Path,LineNo); Reported:=True; end;
 if TryRecoverAsCodePage(S,1252,Recovered,RecoveredCyr) and (RecoveredCyr>=5) then begin
  Issue('UTF8_MOJIBAKE_AS_Windows1252',Path,LineNo); Reported:=True;
 end
 else if TryRecoverAsCodePage(S,1251,Recovered,RecoveredCyr) and (RecoveredCyr>=5) then begin
  Issue('UTF8_MOJIBAKE_AS_Windows1251',Path,LineNo); Reported:=True;
 end
 else if (LatinCount>=5) and (MappedCyr>=5) and (MappedCyr*100>=LatinCount*65) and (MappedCyr>OriginalCyr) then begin
  Issue('KOI8U_AS_LATIN1_MOJIBAKE',Path,LineNo); Reported:=True;
 end;
 if Reported then Inc(BadFiles);
end;
function HasEmbeddedUtf8Cyrillic(const S:RawByteString):Boolean;
var I,P,NextP:SizeInt; C,RunCyr:LongInt;
begin
 HasEmbeddedUtf8Cyrillic:=False;
 for I:=1 to Length(S) do begin
  P:=I; RunCyr:=0;
  while P<=Length(S) do begin
   NextP:=P;
   if not NextUtf8(S,NextP,C) then Break;
   if Cyrillic(C) then Inc(RunCyr)
   else if C>=$80 then Break;
   P:=NextP;
  end;
  if (RunCyr>=5) and ((P-I)>=10) then Exit(True);
 end;
end;

procedure CheckRawLine(const Path:string; LineNo:LongInt; const S:RawByteString);
var I:SizeInt;
begin
 for I:=1 to Length(S) do if WrongGlyph(KoiMap[Ord(S[I])]) then begin
  Issue('KOI8U_BYTE_MAP_CONFLICT',Path,LineNo); Inc(BadFiles); Exit;
 end;
 if HasEmbeddedUtf8Cyrillic(S) then begin
  Issue('UTF8_FRAGMENT_IN_KOI8U_LINE',Path,LineNo); Inc(BadFiles);
 end;
end;
procedure CheckLines(const Path:string; const Data:RawByteString; var HasRaw:Boolean);
var StartAt,I:SizeInt; LineNo,PreviousBadLines:LongInt; Line:RawByteString; AtEnd:Boolean;
begin
 HasRaw:=False; StartAt:=1; I:=1; LineNo:=1;
 while I<=Length(Data)+1 do begin
  AtEnd:=I>Length(Data);
  if AtEnd then Line:=Copy(Data,StartAt,I-StartAt)
  else if Data[I]=#10 then Line:=Copy(Data,StartAt,I-StartAt)
  else begin Inc(I); Continue; end;
  if (Length(Line)>0) and (Line[Length(Line)]=#13) then Delete(Line,Length(Line),1);
  if HasQuestionMarkPlaceholder(Line) then begin
   Issue('QUESTION_MARK_PLACEHOLDER',Path,LineNo);
   Inc(BadFiles);
  end;
  if HasInterleavedPseudoGraphicMojibake(Line) then begin
   Issue('INTERLEAVED_PSEUDOGRAPHIC_MOJIBAKE',Path,LineNo);
   Inc(BadFiles);
  end;
  if ValidUtf8(Line) then CheckUtf8Line(Path,LineNo,Line)
  else begin
   HasRaw:=True;
   PreviousBadLines:=BadLines;
   CheckRawLine(Path,LineNo,Line);
   if BadLines=PreviousBadLines then begin
    Issue('UTF8_BOUNDARY_NON_UTF8',Path,LineNo); Inc(BadFiles);
   end
  end;
  StartAt:=I+1; Inc(LineNo); Inc(I);
 end;
end;
function BinaryExt(const Path:string):Boolean;
var E:string;
begin
 E:=LowerCase(ExtractFileExt(Path));
 { Known physical formats, not text encodings:
   .sens is SENS T5M/T5 transport bytes (see the SENS physical-format contract);
   .binary is explicit binary payload, including archived FASL objects.
   PBM P4 is recognized by its magic/header below; ASCII PBM stays text. }
 BinaryExt:=(E='.png') or (E='.jpg') or (E='.jpeg') or (E='.webp') or (E='.iso') or (E='.img') or
 (E='.qcow2') or (E='.nar') or (E='.xz') or (E='.gz') or (E='.zip') or (E='.7z') or
 (E='.pdf') or (E='.wasm') or (E='.elf') or (E='.o') or (E='.a') or (E='.so') or
 (E='.dll') or (E='.exe') or (E='.ttf') or (E='.otf') or (E='.woff') or (E='.woff2') or
 (E='.mp3') or (E='.mp4') or (E='.wav') or (E='.ico') or (E='.rom') or (E='.bin') or
 (E='.sens') or (E='.binary');
end;
function HasKnownBinaryMagic(const Path:string):Boolean;
var F:TFileStream; B:array[0..7] of Byte; Got:LongInt;
begin
 HasKnownBinaryMagic:=False;
 F:=TFileStream.Create(Path,fmOpenRead or fmShareDenyNone);
 Got:=F.Read(B,SizeOf(B));
 F.Free;
  if (Got>=4) and (B[0]=$7F) and (B[1]=Ord('E')) and
     (B[2]=Ord('L')) and (B[3]=Ord('F')) then Exit(True);
  if (Got>=2) and (B[0]=Ord('M')) and (B[1]=Ord('Z')) then Exit(True);
  if Got>=4 then
   if ((B[0]=$CE) and (B[1]=$FA) and (B[2]=$ED) and (B[3]=$FE)) or
      ((B[0]=$FE) and (B[1]=$ED) and (B[2]=$FA) and (B[3]=$CE)) or
      ((B[0]=$CF) and (B[1]=$FA) and (B[2]=$ED) and (B[3]=$FE)) or
      ((B[0]=$FE) and (B[1]=$ED) and (B[2]=$FA) and (B[3]=$CF)) or
      ((B[0]=$CA) and (B[1]=$FE) and (B[2]=$BA) and (B[3]=$BE)) or
      ((B[0]=$BE) and (B[1]=$BA) and (B[2]=$FE) and (B[3]=$CA)) then
     Exit(True);
  { Binary PBM (P4): the image raster follows the ASCII header. }
  if (Got>=3) and (B[0]=Ord('P')) and (B[1]=Ord('4')) and
     ((B[2]=10) or (B[2]=13) or (B[2]=32) or (B[2]=9)) then
   Exit(True);
end;
function IsGitLfsPointer(const Data:RawByteString):Boolean;
const
 Header = 'version https://git-lfs.github.com/spec/v1';
var
 OidAt, SizeAt: SizeInt;
begin
 OidAt:=Pos(#10+'oid sha256:',Data);
 SizeAt:=Pos(#10+'size ',Data);
 IsGitLfsPointer:=(Copy(Data,1,Length(Header))=Header) and
   (OidAt>0) and (SizeAt>OidAt);
end;
function ReadText(const Path:string; var Data:RawByteString;
  var FailureKind:string):Boolean;
var F:TFileStream; I:SizeInt;
begin
 ReadText:=False; Data:=''; FailureKind:='';
 F:=TFileStream.Create(Path,fmOpenRead or fmShareDenyNone);
 if F.Size>64*1024*1024 then begin
  FailureKind:='TEXT_FILE_TOO_LARGE';
  F.Free;
  Exit;
 end;
 SetLength(Data,F.Size); if F.Size>0 then F.ReadBuffer(Data[1],F.Size);
 F.Free;
 for I:=1 to Length(Data) do
  if Data[I]=#0 then begin
   FailureKind:='NUL_BYTE_IN_TEXT_FILE';
   Exit;
  end;
 ReadText:=True;
end;
procedure ScanFile(const Full,Relative:string);
var Data:RawByteString; HasRaw:Boolean; FailureKind:string;
begin
 if BinaryExt(Relative) then begin
  { Even a binary-named path may be a Git LFS text pointer. It does not
    contain the real content and must not be counted as a scanned binary. }
  if ReadText(Full,Data,FailureKind) and IsGitLfsPointer(Data) then begin
   Inc(Scanned);
   Inc(Unscannable);
   Issue('GIT_LFS_OBJECT_NOT_IN_GIT_BLOB',Relative,1);
   Inc(BadFiles);
   Exit;
  end;
  Inc(Skipped);
  Exit;
 end;
 if HasKnownBinaryMagic(Full) then begin
  Inc(Skipped);
  Exit;
 end;
 Inc(Scanned);
 if not ReadText(Full,Data,FailureKind) then begin
  Inc(Unscannable);
  Issue(FailureKind,Relative,0);
  Inc(BadFiles);
  Exit;
 end;
 if IsGitLfsPointer(Data) then begin
  Inc(Unscannable);
  Issue('GIT_LFS_OBJECT_NOT_IN_GIT_BLOB',Relative,1);
  Inc(BadFiles);
  Exit;
 end;
 CheckLines(Relative,Data,HasRaw);
 if HasRaw then Inc(RawKoi);
end;
procedure ScanDir(const Dir,Relative:string); forward;
procedure ScanDirEntries(const Dir,Relative,Pattern:string;
  HiddenOnly:Boolean);
var R:TSearchRec; Code:LongInt; Full,Rel:string; IsHidden:Boolean;
begin
 Code:=FindFirst(IncludeTrailingPathDelimiter(Dir)+Pattern,faAnyFile,R);
 if Code<>0 then begin
  { Error 2 means this pattern has no matches (common for .*). The directory
    must still exist; other enumeration errors are fatal. }
  if (Code in [2,18]) and DirectoryExists(Dir) then Exit;
  WriteLn(ErrOutput,'ENCODING_SCAN_ERROR: ','cannot enumerate directory '+Dir+
   ' pattern '+Pattern+' (code '+IntToStr(Code)+')');
  Halt(2);
 end;
 repeat
  if (R.Name='.') or (R.Name='..') then Continue;
  IsHidden:=R.Name[1]='.';
  if IsHidden<>HiddenOnly then Continue;
  Full:=IncludeTrailingPathDelimiter(Dir)+R.Name;
  if Relative='' then Rel:=R.Name else Rel:=Relative+'/'+R.Name;
  if (R.Attr and faDirectory)<>0 then ScanDir(Full,Rel)
  else ScanFile(Full,Rel);
 until FindNext(R)<>0;
 FindClose(R);
end;
procedure ScanDir(const Dir,Relative:string);
begin
 { FPC FindFirst('*') does not enumerate dotfiles on every host. Scan
   ordinary and hidden entries separately and filter to avoid duplicates. }
 ScanDirEntries(Dir,Relative,'*',False);
 ScanDirEntries(Dir,Relative,'.*',True);
end;
procedure LoadMap(const Path:string);
var L:TStringList; I,P1,P2,PlusAt,B,C:LongInt; S,F:string;
begin
 for I:=0 to 255 do KoiMap[I]:=-1; L:=TStringList.Create;
  L.LoadFromFile(Path);
  for I:=0 to L.Count-1 do begin
   S:=Trim(L[I]); if (S='') or (S[1]='#') then Continue;
   P1:=Pos(';',S); if P1=0 then Continue;
   P2:=Pos(';',Copy(S,P1+1,MaxInt)); if P2=0 then Continue; P2:=P2+P1;
   B:=StrToIntDef('$'+Copy(S,1,P1-1),-1); F:=Copy(S,P1+1,P2-P1-1); PlusAt:=Pos('+',F);
   if (PlusAt=0) or (B<0) or (B>255) then Continue;
   C:=StrToIntDef('$'+Copy(F,PlusAt+1,MaxInt),-1); if C>=0 then KoiMap[B]:=C;
  end;
 L.Free;
 for I:=0 to 255 do if KoiMap[I]<0 then begin
  WriteLn(ErrOutput,'ENCODING_SCAN_ERROR: ','incomplete KOI8-U map at byte '+IntToStr(I));
  Halt(2);
 end;
end;
procedure LoadWrong(const Path:string);
var L:TStringList; I,J,StartAt,StopAt,FieldNo,C:LongInt; S,F:string;
begin
 SetLength(Wrong,0); L:=TStringList.Create;
  L.LoadFromFile(Path);
  for I:=0 to L.Count-1 do begin
   S:=Trim(L[I]); if (S='') or (S[1]='#') then Continue;
   StartAt:=1; FieldNo:=1;
   while FieldNo<5 do begin
    StopAt:=Pos(';',Copy(S,StartAt,MaxInt)); if StopAt=0 then Break;
    StartAt:=StartAt+StopAt; Inc(FieldNo);
   end;
   if FieldNo<>5 then Continue;
   StopAt:=Pos(';',Copy(S,StartAt,MaxInt));
   if StopAt=0 then F:=Copy(S,StartAt,MaxInt) else F:=Copy(S,StartAt,StopAt-1);
   if (Length(F)<3) or (Copy(F,1,2)<>'U+') then Continue;
   C:=StrToIntDef('$'+Copy(F,3,MaxInt),-1);
   if C>=0 then begin SetLength(Wrong,Length(Wrong)+1); Wrong[High(Wrong)]:=C; end;
  end;
 L.Free;
 if Length(Wrong)<>8 then begin
  WriteLn(ErrOutput,'ENCODING_SCAN_ERROR: ','expected 8 display conflict signatures, got '+IntToStr(Length(Wrong)));
  Halt(2);
 end;
 for I:=0 to High(Wrong) do
  for J:=I+1 to High(Wrong) do
   if Wrong[I]=Wrong[J] then begin
    WriteLn(ErrOutput,'ENCODING_SCAN_ERROR: ','duplicate display conflict signature value '+IntToStr(Wrong[I]));
    Halt(2);
   end;
end;
begin
 if ParamCount<>3 then begin WriteLn('usage: wsm_encoding_scan TREE_ROOT KOI8U_MAP DISPLAY_CONFLICTS'); Halt(2); end;
 LoadMap(ParamStr(2)); LoadWrong(ParamStr(3)); ScanDir(ExpandFileName(ParamStr(1)),'');
 WriteLn('ENCODING_SCAN_SUMMARY files=',Scanned,' binary_skipped=',Skipped,
  ' unscannable=',Unscannable,' raw_non_utf8=',RawKoi,
  ' findings=',BadFiles,' finding_lines=',BadLines);
 if BadFiles<>0 then Halt(1);
 WriteLn('ENCODING_SCAN_PASS: no known encoding corruption found');
end.
