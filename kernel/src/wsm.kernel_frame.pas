{ SPDX-License-Identifier: LicenseRef-VOLNOSTI }
{ Перший статичний кадр Вишні. Не compositor, не event loop і не WASM host. }
unit wsm.kernel_frame;
{$mode objfpc}{$H+}{$J-}
interface
uses wsm.bootinfo,wsm.gop_surface;
function WsmKernelDrawFrame(BootInfo:Pointer):LongInt; cdecl;
implementation
const
  BerryRows=19;
  BerryLeft:array[0..BerryRows-1] of Byte=(8,6,5,3,2,1,1,0,0,0,0,0,1,1,2,3,5,6,8);
  BerryRight:array[0..BerryRows-1] of Byte=(17,19,20,22,23,24,24,25,25,25,25,25,24,24,23,22,20,19,17);
function Color(R,G,B:Byte):TWsmGopColor;
begin Result.Red:=R; Result.Green:=G; Result.Blue:=B; end;
function Abs32(V:LongInt):LongInt; inline;
begin if V<0 then Result:=-V else Result:=V; end;
procedure FillBox(var S:TWsmGopSurface; X1,Y1,X2,Y2:LongInt; const Ink:TWsmGopColor);
begin
  if X1<0 then X1:=0; if Y1<0 then Y1:=0;
  if X2>LongInt(S.Width) then X2:=LongInt(S.Width);
  if Y2>LongInt(S.Height) then Y2:=LongInt(S.Height);
  if (X2>X1) and (Y2>Y1) then WsmGopSurfaceFillRect(S,X1,Y1,X2,Y2,Ink);
end;
procedure DrawLine(var S:TWsmGopSurface; X0,Y0,X1,Y1,Thickness:LongInt; const Ink:TWsmGopColor);
var DX,DY,SX,SY:LongInt; E,T:Int64;
begin
  DX:=Abs32(X1-X0); if X0<X1 then SX:=1 else SX:=-1;
  DY:=-Abs32(Y1-Y0); if Y0<Y1 then SY:=1 else SY:=-1;
  E:=Int64(DX)+Int64(DY);
  while True do begin
    FillBox(S,X0,Y0,X0+Thickness,Y0+Thickness,Ink);
    if (X0=X1) and (Y0=Y1) then Break;
    T:=E*2;
    if T>=DY then begin E:=E+DY; Inc(X0,SX); end;
    if T<=DX then begin E:=E+DX; Inc(Y0,SY); end;
  end;
end;
procedure DrawBerry(var S:TWsmGopSurface; CX,CY,Scale:LongInt; const Ink:TWsmGopColor);
var Row,Y,X1,X2:LongInt;
begin
  for Row:=0 to BerryRows-1 do begin
    X1:=CX+(LongInt(BerryLeft[Row])-12)*Scale;
    X2:=CX+(LongInt(BerryRight[Row])-12)*Scale;
    for Y:=0 to Scale-1 do
      FillBox(S,X1,CY+(Row-9)*Scale+Y,X2,CY+(Row-9)*Scale+Y+1,Ink);
  end;
end;
procedure DrawLeaf(var S:TWsmGopSurface; RX,RY,Direction,Scale:LongInt; const LeafInk,VeinInk:TWsmGopColor);
var TX,TY,W:LongInt;
begin
  W:=7*Scale; TX:=RX+Direction*18*Scale; TY:=RY-13*Scale;
  DrawLine(S,RX,RY,TX,TY,W div 4+1,LeafInk);
  DrawLine(S,RX,RY,TX,TY,Scale,VeinInk);
  DrawLine(S,RX+Direction*4*Scale,RY-3*Scale,RX+Direction*12*Scale,RY-12*Scale,Scale,VeinInk);
end;
procedure DrawCherry(var S:TWsmGopSurface; CX,CY,Scale:LongInt);
var Stem,Leaf,Vein,Berry,Highlight:TWsmGopColor; JX,JY:LongInt;
begin
  Stem:=Color(86,151,93); Leaf:=Color(60,166,94); Vein:=Color(176,224,153);
  Berry:=Color(228,42,71); Highlight:=Color(255,142,151);
  JX:=CX; JY:=CY-18*Scale;
  DrawLine(S,CX-8*Scale,CY-6*Scale,JX,JY,2*Scale,Stem);
  DrawLine(S,CX+8*Scale,CY-6*Scale,JX,JY,2*Scale,Stem);
  DrawLeaf(S,JX,JY,-1,Scale,Leaf,Vein);
  DrawLeaf(S,JX+Scale,JY,1,Scale,Leaf,Vein);
  DrawBerry(S,CX-10*Scale,CY+5*Scale,Scale,Berry);
  DrawBerry(S,CX+10*Scale,CY+5*Scale,Scale,Berry);
  FillBox(S,CX-17*Scale,CY+Scale,CX-14*Scale,CY+4*Scale,Highlight);
  FillBox(S,CX+3*Scale,CY+Scale,CX+6*Scale,CY+4*Scale,Highlight);
end;
procedure DrawPanel(var S:TWsmGopSurface; L,T,R,B,W:LongInt; const Ink:TWsmGopColor);
begin
  FillBox(S,L,T,R,T+W,Ink); FillBox(S,L,B-W,R,B,Ink);
  FillBox(S,L,T,L+W,B,Ink); FillBox(S,R-W,T,R,B,Ink);
end;
function WsmKernelDrawFrame(BootInfo:Pointer):LongInt; cdecl; public name 'wsm_kernel_draw_frame';
var FB:TWsmFramebufferInfo; S:TWsmGopSurface; Diagnostic:QWord;
  BootStatus:TWsmBootInfoStatus; GopStatus:Byte;
  Scale,CX,CY,L,T,R,B:LongInt; BG,Panel,Border,Accent,Muted:TWsmGopColor;
begin
  Result:=1;
  BootStatus:=WsmBootInfoReadFramebuffer(BootInfo,FB,Diagnostic);
  if BootStatus<>WSM_BOOTINFO_STATUS_OK then Exit;
  GopStatus:=WsmGopSurfaceInit(S,FB.Buffer,FB.ByteLength,FB.Width,FB.Height,FB.Stride,FB.BytesPerPixel,FB.PixelFormat);
  if GopStatus<>WSM_GOP_STATUS_OK then begin Result:=2; Exit; end;
  if (S.Width<320) or (S.Height<200) or (S.Width>16384) or (S.Height>16384) then begin Result:=3; Exit; end;
  Scale:=LongInt(S.Width div 160);
  if LongInt(S.Height div 120)<Scale then Scale:=LongInt(S.Height div 120);
  if Scale<1 then Scale:=1; if Scale>12 then Scale:=12;
  CX:=LongInt(S.Width div 2); CY:=LongInt(S.Height*56 div 100);
  BG:=Color(13,23,39); Panel:=Color(25,42,61); Border:=Color(99,137,157);
  Accent:=Color(232,58,82); Muted:=Color(79,115,132);
  WsmGopSurfaceSetClipWhole(S);
  FillBox(S,0,0,LongInt(S.Width),LongInt(S.Height),BG);
  FillBox(S,0,0,LongInt(S.Width),8*Scale,Accent);
  FillBox(S,0,LongInt(S.Height)-5*Scale,LongInt(S.Width),LongInt(S.Height),Muted);
  L:=LongInt(S.Width div 8); R:=LongInt(S.Width-S.Width div 8);
  T:=LongInt(S.Height div 7); B:=LongInt(S.Height-S.Height div 7);
  FillBox(S,L,T,R,B,Panel); DrawPanel(S,L,T,R,B,2*Scale,Border);
  DrawCherry(S,CX,CY,Scale);
  FillBox(S,CX-33*Scale,B-16*Scale,CX+33*Scale,B-12*Scale,Accent);
  FillBox(S,CX-18*Scale,B-8*Scale,CX+18*Scale,B-6*Scale,Muted);
  Result:=0;
end;
end.
