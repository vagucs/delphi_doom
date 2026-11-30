unit Doom.Attack;

{
  DOOM generic portado do python_doom para Delphi FireMonkey.

  Por Wagner Nunes da Silva

  vagucs@bol.com.br
  vagucs@vagucs.com.br
  vagucs@gmail.com

  www.vagucs.com.br

  P_AimLineAttack, P_LineAttack e o teste de passo do node_doom.
}

interface

uses
  Doom.World;

function MissileSlope(World: TWorld; X, Y, Z, Height: Integer; Angle: Cardinal;
  Skip: TMapThing = nil): Integer;
function MissileAim(World: TWorld; X, Y, Z, Height: Integer; Angle: Cardinal;
  out Fired: Cardinal; Skip: TMapThing = nil): Integer;
function ShotThing(World: TWorld; X, Y, Z, Height: Integer; Aim, Shot: Cardinal; Range: Integer;
  out Wall: TLine; out StopLine: TLine; out StopZ: Integer; AimSlope: Integer): TMapThing;
function GunTrace(World: TWorld; Source: TMapThing; X, Y, Z, Height: Integer; Aim, Shot: Cardinal;
  Range: Integer; out Blocked: Boolean; out StopLine: TLine; out StopZ: Integer): TMapThing;
function SkyPuffSkip(Ln: TLine; HitZ: Integer): Boolean;
function CanStep(World: TWorld; Th: TMapThing; NX, NY: Integer; out BlockLn: TLine): Boolean;
function LedgeBlocks(World: TWorld; Th: TMapThing; NX, NY: Integer): Boolean;
function ThingFixedX(Th: TMapThing): Integer;
function ThingFixedY(Th: TMapThing): Integer;
function ThingBaseZ(World: TWorld; Th: TMapThing): Integer;
procedure Gap(Ln: TLine; out OpenTop, OpenBot: Integer);
function BoxMiss(L, R, B, T: Integer; Ln: TLine): Boolean;
function LineBlocksBox(L, R, B, T: Integer; Ln: TLine): Integer;
function BoxFloor(World: TWorld; X, Y, Rad: Integer): Integer;
function OnLine(X, Y: Integer; Ln: TLine): Integer;

implementation

uses
  Doom.Compat, Doom.Tables;

const
  FRACUNIT = 65536;
  MAXSTEP = 24 * FRACUNIT;
  ML_BLOCKING = 1;
  ML_BLOCKMONSTERS = 2;
  ML_TWOSIDED = 4;
  MF_SOLID = 2;
  MF_SHOOTABLE = 4;

type
  TIntercept = record
    Frac: Integer;
    Used: Boolean;
    IsLine: Boolean;
    Line: TLine;
    Thing: TMapThing;
  end;

function ThingFixedX(Th: TMapThing): Integer;
begin
  Result := AsI32(Int64(Th.X) * FRACUNIT + Th.XFrac);
end;

function ThingFixedY(Th: TMapThing): Integer;
begin
  Result := AsI32(Int64(Th.Y) * FRACUNIT + Th.YFrac);
end;

function ThingBaseZ(World: TWorld; Th: TMapThing): Integer;
var
  Sub: TSubsector;
begin
  Result := 0;
  if Th = nil then
    Exit;
  if Th.HasZ then
    Exit(Th.Z);
  Sub := World.PointInSubsector(ThingFixedX(Th), ThingFixedY(Th));
  if (Sub = nil) or (Sub.Sector = nil) then
    Exit;
  if (Th.ActorFlags and 256) <> 0 then
    Result := AsI32(Int64(Sub.Sector.CeilingHeight) - Th.BodyHeight)
  else
    Result := Sub.Sector.FloorHeight;
end;

function ShotZ(World: TWorld; Th: TMapThing): Integer;
begin
  // A step onto a lip leaves the centre over the low sector while vanilla
  // floorz is the highest floor under the radius. Shots use that height.
  if (Th <> nil) and Th.StandKnown and not Th.HasZ then
    Exit(Th.StandZ);
  Result := ThingBaseZ(World, Th);
end;

function BodyHeight(Th: TMapThing): Integer;
begin
  if (Th <> nil) and (Th.BodyHeight > 0) then
    Result := Th.BodyHeight
  else
    Result := 56 * FRACUNIT;
end;

function OnLine(X, Y: Integer; Ln: TLine): Integer;
var
  Dx, Dy: Integer;
begin
  if (Ln = nil) or (Ln.V1 = nil) then
    Exit(0);
  if Ln.Dx = 0 then
  begin
    if X <= Ln.V1.X then
      Exit(Ord(Ln.Dy > 0));
    Exit(Ord(Ln.Dy < 0));
  end;
  if Ln.Dy = 0 then
  begin
    if Y <= Ln.V1.Y then
      Exit(Ord(Ln.Dx < 0));
    Exit(Ord(Ln.Dx > 0));
  end;
  Dx := AsI32(Int64(X) - Ln.V1.X);
  Dy := AsI32(Int64(Y) - Ln.V1.Y);
  if FixedMul(Dy, SHar32(Ln.Dx, 16)) < FixedMul(SHar32(Ln.Dy, 16), Dx) then
    Result := 0
  else
    Result := 1;
end;

function OnDiv(X, Y, Ox, Oy, Dx, Dy: Integer): Integer;
var
  Adx, Ady: Integer;
  Bits: Cardinal;
begin
  if Dx = 0 then
  begin
    if X <= Ox then
      Exit(Ord(Dy > 0));
    Exit(Ord(Dy < 0));
  end;
  if Dy = 0 then
  begin
    if Y <= Oy then
      Exit(Ord(Dx < 0));
    Exit(Ord(Dx > 0));
  end;
  Adx := AsI32(Int64(X) - Ox);
  Ady := AsI32(Int64(Y) - Oy);
  Bits := Cardinal(Dy) xor Cardinal(Dx) xor Cardinal(Adx) xor Cardinal(Ady);
  if (Bits and $80000000) <> 0 then
  begin
    if ((Cardinal(Dy) xor Cardinal(Adx)) and $80000000) <> 0 then
      Exit(1);
    Exit(0);
  end;
  if FixedMul(SHar32(Ady, 8), SHar32(Dx, 8)) < FixedMul(SHar32(Dy, 8), SHar32(Adx, 8)) then
    Result := 0
  else
    Result := 1;
end;

function CrossFrac(X1, Y1, Dx1, Dy1, X2, Y2, Dx2, Dy2: Integer): Integer;
var
  Den, Num: Integer;
begin
  Den := AsI32(Int64(FixedMul(SHar32(Dy2, 8), Dx1)) - FixedMul(SHar32(Dx2, 8), Dy1));
  if Den = 0 then
    Exit(0);
  Num := AsI32(Int64(FixedMul(SHar32(AsI32(Int64(X2) - X1), 8), Dy2)) +
    FixedMul(SHar32(AsI32(Int64(Y1) - Y2), 8), Dx2));
  Result := FixedDiv(Num, Den);
end;

procedure PushHit(var Hits: TArray<TIntercept>; var Count, Frac: Integer; IsLine: Boolean;
  Ln: TLine; Th: TMapThing);
var
  Hit: TIntercept;
begin
  if Frac < 0 then
    Exit;
  if Count > High(Hits) then
    SetLength(Hits, Count + 32);
  Hit.Frac := Frac;
  Hit.Used := False;
  Hit.IsLine := IsLine;
  Hit.Line := Ln;
  Hit.Thing := Th;
  Hits[Count] := Hit;
  Inc(Count);
end;

procedure Collect(World: TWorld; X1, Y1, X2, Y2: Integer; var Hits: TArray<TIntercept>; var Count: Integer);
var
  I, Dx, Dy, S1, S2, Frac, Tx, Ty, Rad, Xa, Ya, Xb, Yb: Integer;
  Ln: TLine;
  Th: TMapThing;
  Big, Positive: Boolean;
begin
  Count := 0;
  Dx := AsI32(Int64(X2) - X1);
  Dy := AsI32(Int64(Y2) - Y1);
  Big := (Abs(Dx) > 16 * FRACUNIT) or (Abs(Dy) > 16 * FRACUNIT);
  for I := 0 to World.LineCount - 1 do
  begin
    Ln := World.LineAt(I);
    if (Ln = nil) or (Ln.V1 = nil) or (Ln.V2 = nil) then
      Continue;
    if Big then
    begin
      S1 := OnDiv(Ln.V1.X, Ln.V1.Y, X1, Y1, Dx, Dy);
      S2 := OnDiv(Ln.V2.X, Ln.V2.Y, X1, Y1, Dx, Dy);
    end
    else
    begin
      S1 := OnLine(X1, Y1, Ln);
      S2 := OnLine(AsI32(Int64(X1) + Dx), AsI32(Int64(Y1) + Dy), Ln);
    end;
    if S1 = S2 then
      Continue;
    Frac := CrossFrac(X1, Y1, Dx, Dy, Ln.V1.X, Ln.V1.Y, Ln.Dx, Ln.Dy);
    PushHit(Hits, Count, Frac, True, Ln, nil);
  end;
  Positive := AsI32(Int64(Cardinal(Dx) xor Cardinal(Dy))) > 0;
  for I := 0 to World.ThingCount - 1 do
  begin
    Th := World.ThingAt(I);
    if (Th = nil) or Th.Dead or (Th.Health <= 0) or ((Th.ActorFlags and MF_SHOOTABLE) = 0) then
      Continue;
    Tx := ThingFixedX(Th);
    Ty := ThingFixedY(Th);
    if not World.TraceVisits(X1, Y1, X2, Y2, Tx, Ty) then
      Continue;
    Rad := Th.Radius;
    if Rad < FRACUNIT then
      Rad := 16 * FRACUNIT;
    Xa := AsI32(Int64(Tx) - Rad);
    Xb := AsI32(Int64(Tx) + Rad);
    if Positive then
    begin
      Ya := AsI32(Int64(Ty) + Rad);
      Yb := AsI32(Int64(Ty) - Rad);
    end
    else
    begin
      Ya := AsI32(Int64(Ty) - Rad);
      Yb := AsI32(Int64(Ty) + Rad);
    end;
    if OnDiv(Xa, Ya, X1, Y1, Dx, Dy) = OnDiv(Xb, Yb, X1, Y1, Dx, Dy) then
      Continue;
    Frac := CrossFrac(X1, Y1, Dx, Dy, Xa, Ya, AsI32(Int64(Xb) - Xa), AsI32(Int64(Yb) - Ya));
    PushHit(Hits, Count, Frac, False, nil, Th);
  end;
end;

function TakeNext(var Hits: TArray<TIntercept>; Count: Integer): Integer;
var
  I, Best, Dist: Integer;
begin
  Result := -1;
  Dist := MaxInt;
  Best := -1;
  for I := 0 to Count - 1 do
    if (not Hits[I].Used) and (Hits[I].Frac < Dist) then
    begin
      Dist := Hits[I].Frac;
      Best := I;
    end;
  if (Best < 0) or (Dist > FRACUNIT) then
    Exit;
  Hits[Best].Used := True;
  Result := Best;
end;

procedure Ends(X, Y, Z, Height: Integer; Angle: Cardinal; Range: Integer; out X2, Y2, ShootZ: Integer);
begin
  X2 := AsI32(Int64(X) + Int64(SHar32(Range, 16)) * FineCos(Angle));
  Y2 := AsI32(Int64(Y) + Int64(SHar32(Range, 16)) * FineSin(Angle));
  ShootZ := AsI32(Int64(Z) + (Height div 2) + 8 * FRACUNIT);
end;

procedure Gap(Ln: TLine; out OpenTop, OpenBot: Integer);
begin
  OpenTop := 0;
  OpenBot := 0;
  if (Ln = nil) or (Ln.FrontSector = nil) or (Ln.BackSector = nil) then
    Exit;
  if Ln.FrontSector.CeilingHeight < Ln.BackSector.CeilingHeight then
    OpenTop := Ln.FrontSector.CeilingHeight
  else
    OpenTop := Ln.BackSector.CeilingHeight;
  if Ln.FrontSector.FloorHeight > Ln.BackSector.FloorHeight then
    OpenBot := Ln.FrontSector.FloorHeight
  else
    OpenBot := Ln.BackSector.FloorHeight;
end;

function AimOne(World: TWorld; X, Y, Z, Height: Integer; Angle: Cardinal; Range: Integer;
  Skip: TMapThing; out Found: Boolean): Integer;
var
  X2, Y2, ShootZ, Dist, OpenTop, OpenBot, TopS, BotS, ThingTop, ThingBot, Pick, Guard: Integer;
  Hits: TArray<TIntercept>;
  Count: Integer;
  Ln: TLine;
  Th: TMapThing;
  Tz: Integer;
begin
  Result := 0;
  Found := False;
  Ends(X, Y, Z, Height, Angle, Range, X2, Y2, ShootZ);
  SetLength(Hits, 64);
  Collect(World, X, Y, X2, Y2, Hits, Count);
  TopS := (100 * FRACUNIT) div 160;
  BotS := -TopS;
  Guard := Count + 1;
  while Guard > 0 do
  begin
    Dec(Guard);
    Pick := TakeNext(Hits, Count);
    if Pick < 0 then
      Break;
    if Hits[Pick].IsLine then
    begin
      Ln := Hits[Pick].Line;
      if (Ln = nil) or ((Ln.Flags and ML_TWOSIDED) = 0) or (Ln.BackSector = nil) then
        Exit;
      Gap(Ln, OpenTop, OpenBot);
      if OpenBot >= OpenTop then
        Exit;
      Dist := FixedMul(Range, Hits[Pick].Frac);
      if Dist = 0 then
        Dist := 1;
      if Ln.FrontSector.FloorHeight <> Ln.BackSector.FloorHeight then
      begin
        Tz := FixedDiv(AsI32(Int64(OpenBot) - ShootZ), Dist);
        if Tz > BotS then
          BotS := Tz;
      end;
      if Ln.FrontSector.CeilingHeight <> Ln.BackSector.CeilingHeight then
      begin
        Tz := FixedDiv(AsI32(Int64(OpenTop) - ShootZ), Dist);
        if Tz < TopS then
          TopS := Tz;
      end;
      if TopS <= BotS then
        Exit;
    end
    else
    begin
      Th := Hits[Pick].Thing;
      if Th = Skip then
        Continue;
      Dist := FixedMul(Range, Hits[Pick].Frac);
      if Dist = 0 then
        Dist := 1;
      Tz := ShotZ(World, Th);
      ThingTop := FixedDiv(AsI32(Int64(Tz) + BodyHeight(Th) - ShootZ), Dist);
      ThingBot := FixedDiv(AsI32(Int64(Tz) - ShootZ), Dist);
      if (ThingTop < BotS) or (ThingBot > TopS) then
        Continue;
      if ThingTop > TopS then
        ThingTop := TopS;
      if ThingBot < BotS then
        ThingBot := BotS;
      Found := True;
      Exit((ThingTop + ThingBot) div 2);
    end;
  end;
end;

function MissileAim(World: TWorld; X, Y, Z, Height: Integer; Angle: Cardinal;
  out Fired: Cardinal; Skip: TMapThing = nil): Integer;
var
  Found: Boolean;
  Shift, Ang: Cardinal;
  Range, Slope: Integer;
begin
  // P_SpawnPlayerMissile: the angle that actually sees a target is the one
  // the rocket flies. Bullets keep the gun angle and only borrow the slope.
  Fired := Angle;
  Result := 0;
  if World = nil then
    Exit;
  Range := 16 * 64 * FRACUNIT;
  Shift := AsU32(Int64(Angle) + (1 shl 26));
  Ang := Angle;
  Slope := AimOne(World, X, Y, Z, Height, Ang, Range, Skip, Found);
  if Found then
  begin
    Fired := Ang;
    Exit(Slope);
  end;
  Ang := Shift;
  Slope := AimOne(World, X, Y, Z, Height, Ang, Range, Skip, Found);
  if Found then
  begin
    Fired := Ang;
    Exit(Slope);
  end;
  Ang := AsU32(Int64(Shift) - (2 shl 26));
  Slope := AimOne(World, X, Y, Z, Height, Ang, Range, Skip, Found);
  if Found then
  begin
    Fired := Ang;
    Result := Slope;
  end;
end;

function MissileSlope(World: TWorld; X, Y, Z, Height: Integer; Angle: Cardinal;
  Skip: TMapThing = nil): Integer;
var
  Fired: Cardinal;
begin
  Result := MissileAim(World, X, Y, Z, Height, Angle, Fired, Skip);
end;

function TraceShot(World: TWorld; Source: TMapThing; X, Y, Z, Height: Integer; Angle: Cardinal;
  Range, Slope: Integer; out Wall: TLine; out Stopped: Boolean; out StopLine: TLine;
  out StopZ: Integer): TMapThing;
var
  X2, Y2, ShootZ, Dist, OpenTop, OpenBot, Pick, Guard, Tz, Adj: Integer;
  Hits: TArray<TIntercept>;
  Count: Integer;
  Ln: TLine;
  Th: TMapThing;
  Stop: Boolean;
begin
  Result := nil;
  Wall := nil;
  Stopped := False;
  StopLine := nil;
  StopZ := 0;
  Ends(X, Y, Z, Height, Angle, Range, X2, Y2, ShootZ);
  SetLength(Hits, 64);
  Collect(World, X, Y, X2, Y2, Hits, Count);
  Guard := Count + 1;
  while Guard > 0 do
  begin
    Dec(Guard);
    Pick := TakeNext(Hits, Count);
    if Pick < 0 then
      Break;
    if Hits[Pick].IsLine then
    begin
      Ln := Hits[Pick].Line;
      if (Ln <> nil) and (Ln.Special <> 0) and (Wall = nil) then
        Wall := Ln;
      Stop := (Ln = nil) or (Ln.BackSector = nil) or ((Ln.Flags and ML_TWOSIDED) = 0);
      if not Stop then
      begin
        Gap(Ln, OpenTop, OpenBot);
        Dist := FixedMul(Range, Hits[Pick].Frac);
        if Dist = 0 then
          Dist := 1;
        if (Ln.FrontSector <> nil) and (Ln.FrontSector.FloorHeight <> Ln.BackSector.FloorHeight) and
          (FixedDiv(AsI32(Int64(OpenBot) - ShootZ), Dist) > Slope) then
          Stop := True;
        if (not Stop) and (Ln.FrontSector <> nil) and
          (Ln.FrontSector.CeilingHeight <> Ln.BackSector.CeilingHeight) and
          (FixedDiv(AsI32(Int64(OpenTop) - ShootZ), Dist) < Slope) then
          Stop := True;
      end;
      if Stop then
      begin
        if Wall = nil then
          Wall := Ln;
        StopLine := Ln;
        Adj := Hits[Pick].Frac;
        if Range <> 0 then
          Adj := Adj - FixedDiv(4 * FRACUNIT, Range);
        if Adj < 0 then
          Adj := 0;
        StopZ := AsI32(Int64(ShootZ) + FixedMul(Slope, FixedMul(Adj, Range)));
        Stopped := True;
        Exit;
      end;
    end
    else
    begin
      Th := Hits[Pick].Thing;
      if Th = Source then
        Continue;
      Dist := FixedMul(Range, Hits[Pick].Frac);
      if Dist = 0 then
        Dist := 1;
      Tz := ShotZ(World, Th);
      if FixedDiv(AsI32(Int64(Tz) + BodyHeight(Th) - ShootZ), Dist) < Slope then
        Continue;
      if FixedDiv(AsI32(Int64(Tz) - ShootZ), Dist) > Slope then
        Continue;
      Result := Th;
      Exit;
    end;
  end;
end;

function RaySide(X, Y, Ox, Oy, Dx, Dy: Integer): Integer;
var
  Left, Right: Int64;
begin
  Left := Int64(AsI32(Int64(Y) - Oy)) * Dx;
  Right := Int64(Dy) * AsI32(Int64(X) - Ox);
  if Left < Right then
    Result := 0
  else
    Result := 1;
end;

function Cuts(Ax, Ay, Bx, By, Cx, Cy, Ex, Ey: Integer): Boolean;
var
  Sdx, Sdy, Ldx, Ldy: Integer;
begin
  Sdx := AsI32(Int64(Bx) - Ax);
  Sdy := AsI32(Int64(By) - Ay);
  Ldx := AsI32(Int64(Ex) - Cx);
  Ldy := AsI32(Int64(Ey) - Cy);
  Result := (RaySide(Cx, Cy, Ax, Ay, Sdx, Sdy) <> RaySide(Ex, Ey, Ax, Ay, Sdx, Sdy)) and
    (RaySide(Ax, Ay, Cx, Cy, Ldx, Ldy) <> RaySide(Bx, By, Cx, Cy, Ldx, Ldy));
end;

function Cylinder(World: TWorld; X, Y, Z, Height: Integer; Angle: Cardinal; Range, Slope: Integer): TMapThing;
var
  Dx, Dy, ShootZ, I, J, Rad, Cx, Cy, BestAlong, Along, Pass, Feet, OpenTop, OpenBot, Dist: Integer;
  Th, Best: TMapThing;
  Ln: TLine;
  RelX, RelY, Cross, Dot: Int64;
  Len2: Extended;
  Blocked: Boolean;
begin
  Result := nil;
  Dx := AsI32(Int64(SHar32(Range, 16)) * FineCos(Angle));
  Dy := AsI32(Int64(SHar32(Range, 16)) * FineSin(Angle));
  if (Dx = 0) and (Dy = 0) then
    Exit;
  ShootZ := AsI32(Int64(Z) + (Height div 2) + 8 * FRACUNIT);
  Len2 := Dx * 1.0 * Dx + Dy * 1.0 * Dy;
  if Len2 <= 0 then
    Exit;
  BestAlong := MaxInt;
  Best := nil;
  for I := 0 to World.ThingCount - 1 do
  begin
    Th := World.ThingAt(I);
    if (Th = nil) or Th.Dead or (Th.Health <= 0) or ((Th.ActorFlags and MF_SHOOTABLE) = 0) then
      Continue;
    Rad := Th.Radius;
    if Rad < FRACUNIT then
      Rad := 20 * FRACUNIT;
    for Pass := 0 to 1 do
    begin
      if Pass = 0 then
      begin
        Cx := ThingFixedX(Th);
        Cy := ThingFixedY(Th);
      end
      else
      begin
        Cx := AsI32(Int64(Th.X) * FRACUNIT);
        Cy := AsI32(Int64(Th.Y) * FRACUNIT);
      end;
      RelX := Int64(Cx) - X;
      RelY := Int64(Cy) - Y;
      Dot := RelX * Dx + RelY * Dy;
      if Dot <= 0 then
        Continue;
      Cross := RelX * Dy - RelY * Dx;
      if Cross * 1.0 * Cross > Rad * 1.0 * Rad * Len2 then
        Continue;
      Along := Round(Dot * 1.0 / Len2 * FRACUNIT);
      if (Along <= 0) or (Along > FRACUNIT) or (Along >= BestAlong) then
        Continue;
      Dist := FixedMul(Range, Along);
      if Dist <= 0 then
        Dist := 1;
      Feet := ShotZ(World, Th);
      // PTR_ShootTraverse: the pellet's slope has to meet the body. The eye
      // height alone hits a barrel the shot has already climbed over.
      if FixedDiv(AsI32(Int64(Feet) + BodyHeight(Th) - ShootZ), Dist) < Slope then
        Continue;
      if FixedDiv(AsI32(Int64(Feet) - ShootZ), Dist) > Slope then
        Continue;
      Blocked := False;
      for J := 0 to World.LineCount - 1 do
      begin
        Ln := World.LineAt(J);
        if (Ln = nil) or (Ln.V1 = nil) or (Ln.V2 = nil) then
          Continue;
        if (Ln.BackSector <> nil) and ((Ln.Flags and ML_TWOSIDED) <> 0) then
        begin
          Gap(Ln, OpenTop, OpenBot);
          if OpenBot < OpenTop then
            Continue;
        end;
        if Cuts(X, Y, Cx, Cy, Ln.V1.X, Ln.V1.Y, Ln.V2.X, Ln.V2.Y) then
        begin
          Blocked := True;
          Break;
        end;
      end;
      if Blocked then
        Continue;
      BestAlong := Along;
      Best := Th;
      Break;
    end;
  end;
  Result := Best;
end;

function ShotThing(World: TWorld; X, Y, Z, Height: Integer; Aim, Shot: Cardinal; Range: Integer;
  out Wall: TLine; out StopLine: TLine; out StopZ: Integer; AimSlope: Integer): TMapThing;
var
  Slope: Integer;
  Stopped: Boolean;
begin
  Wall := nil;
  StopLine := nil;
  StopZ := 0;
  Result := nil;
  if World = nil then
    Exit;
  // P_BulletSlope runs once for the whole burst. Re-aiming after a pellet
  // kills the target sends the rest of the shot through the opening.
  Slope := AimSlope;
  Result := TraceShot(World, nil, X, Y, Z, Height, Shot, Range, Slope, Wall, Stopped, StopLine, StopZ);
  if not Stopped then
  begin
    StopLine := nil;
    StopZ := 0;
  end;
  // A wall already closed the shot. The cylinder would hit a barrel behind it
  // and spend the pain-chance roll that vanilla never draws (DEMO1 tic 175).
  if (Result = nil) and not Stopped then
    Result := Cylinder(World, X, Y, Z, Height, Shot, Range, Slope);
end;

function GunTrace(World: TWorld; Source: TMapThing; X, Y, Z, Height: Integer; Aim, Shot: Cardinal;
  Range: Integer; out Blocked: Boolean; out StopLine: TLine; out StopZ: Integer): TMapThing;
var
  Slope: Integer;
  Wall: TLine;
begin
  Blocked := False;
  StopLine := nil;
  StopZ := 0;
  Result := nil;
  if World = nil then
    Exit;
  Slope := MissileSlope(World, X, Y, Z, Height, Aim, Source);
  Result := TraceShot(World, Source, X, Y, Z, Height, Shot, Range, Slope, Wall, Blocked, StopLine, StopZ);
end;

function SkyPuffSkip(Ln: TLine; HitZ: Integer): Boolean;
begin
  // A shot that leaves through F_SKY1 draws no puff, so those four randoms never happen.
  Result := False;
  if (Ln = nil) or (Ln.FrontSector = nil) then
    Exit;
  if Ln.FrontSector.CeilingPic <> 'F_SKY1' then
    Exit;
  if HitZ > Ln.FrontSector.CeilingHeight then
    Exit(True);
  if (Ln.BackSector <> nil) and (Ln.BackSector.CeilingPic = 'F_SKY1') then
    Result := True;
end;

function BoxMiss(L, R, B, T: Integer; Ln: TLine): Boolean;
begin
  Result := (Ln = nil) or (Ln.V1 = nil) or (R <= Ln.BBox[0]) or (L >= Ln.BBox[1]) or
    (T <= Ln.BBox[2]) or (B >= Ln.BBox[3]);
end;

function LineBlocksBox(L, R, B, T: Integer; Ln: TLine): Integer;
var
  P1, P2: Integer;
begin
  if Ln.Dx = 0 then
  begin
    P1 := Ord(R >= Ln.V1.X);
    P2 := Ord(L >= Ln.V1.X);
    if Ln.Dy > 0 then
    begin
      P1 := P1 xor 1;
      P2 := P2 xor 1;
    end;
  end
  else if Ln.Dy = 0 then
  begin
    P1 := Ord(T <= Ln.V1.Y);
    P2 := Ord(B <= Ln.V1.Y);
    if Ln.Dx < 0 then
    begin
      P1 := P1 xor 1;
      P2 := P2 xor 1;
    end;
  end
  else if (Ln.Dy > 0) = (Ln.Dx > 0) then
  begin
    P1 := OnLine(L, T, Ln);
    P2 := OnLine(R, B, Ln);
  end
  else
  begin
    P1 := OnLine(R, T, Ln);
    P2 := OnLine(L, B, Ln);
  end;
  if P1 = P2 then
    Result := P1
  else
    Result := -1;
end;

function BoxFloor(World: TWorld; X, Y, Rad: Integer): Integer;
var
  L, R, B, T, I, OpenTop, OpenBot: Integer;
  Ln: TLine;
  Sub: TSubsector;
begin
  Result := 0;
  if World = nil then
    Exit;
  if Rad < 8 * FRACUNIT then
    Rad := 16 * FRACUNIT;
  L := AsI32(Int64(X) - Rad);
  R := AsI32(Int64(X) + Rad);
  B := AsI32(Int64(Y) - Rad);
  T := AsI32(Int64(Y) + Rad);
  Sub := World.PointInSubsector(X, Y);
  if (Sub = nil) or (Sub.Sector = nil) then
    Exit;
  Result := Sub.Sector.FloorHeight;
  for I := 0 to World.LineCount - 1 do
  begin
    Ln := World.LineAt(I);
    if BoxMiss(L, R, B, T, Ln) then
      Continue;
    if LineBlocksBox(L, R, B, T, Ln) <> -1 then
      Continue;
    if (Ln.BackSector = nil) or (Ln.FrontSector = nil) then
      Continue;
    Gap(Ln, OpenTop, OpenBot);
    if OpenBot > Result then
      Result := OpenBot;
  end;
end;

function LedgeBlocks(World: TWorld; Th: TMapThing; NX, NY: Integer): Boolean;
var
  X, Y, Rad, L, R, B, T, OpenTop, OpenBot, FloorZ, DropZ, HereZ: Integer;
  Ln: TLine;
  Sub: TSubsector;
  Walk: TBoxWalk;
begin
  // P_TryMove: a corner of the box can hang over a ledge the centre never
  // crosses. floorz is the highest opening under the box, dropoffz the lowest
  // floor. A rise above 24, or a drop above 24 for a monster that does not
  // float and does not have MF_DROPOFF, refuses the step.
  Result := False;
  if (World = nil) or (Th = nil) then
    Exit;
  if Th.StepDir >= 0 then
  begin
    X := AsI32(Int64(NX) * FRACUNIT + Th.StepFX);
    Y := AsI32(Int64(NY) * FRACUNIT + Th.StepFY);
  end
  else
  begin
    X := AsI32(Int64(NX) * FRACUNIT);
    Y := AsI32(Int64(NY) * FRACUNIT);
  end;
  Rad := Th.Radius;
  if Rad < 8 * FRACUNIT then
    Rad := 16 * FRACUNIT;
  L := AsI32(Int64(X) - Rad);
  R := AsI32(Int64(X) + Rad);
  B := AsI32(Int64(Y) - Rad);
  T := AsI32(Int64(Y) + Rad);
  Sub := World.PointInSubsector(X, Y);
  if (Sub = nil) or (Sub.Sector = nil) then
    Exit;
  FloorZ := Sub.Sector.FloorHeight;
  DropZ := FloorZ;
  World.StartBoxWalk(Walk, L, B, R, T);
  while World.NextBoxLine(Walk, Ln) do
  begin
    if BoxMiss(L, R, B, T, Ln) then
      Continue;
    if LineBlocksBox(L, R, B, T, Ln) <> -1 then
      Continue;
    if (Ln.BackSector = nil) or (Ln.FrontSector = nil) then
      Continue;
    Gap(Ln, OpenTop, OpenBot);
    if OpenBot > FloorZ then
      FloorZ := OpenBot;
    if Ln.FrontSector.FloorHeight < Ln.BackSector.FloorHeight then
    begin
      if Ln.FrontSector.FloorHeight < DropZ then
        DropZ := Ln.FrontSector.FloorHeight;
    end
    else if Ln.BackSector.FloorHeight < DropZ then
      DropZ := Ln.BackSector.FloorHeight;
  end;
  HereZ := ThingBaseZ(World, Th);
  if AsI32(Int64(FloorZ) - HereZ) > MAXSTEP then
    Exit(True);
  if (not Th.Floats) and ((Th.ActorFlags and $400) = 0) and
    (AsI32(Int64(FloorZ) - DropZ) > MAXSTEP) then
    Exit(True);
end;

function CanStep(World: TWorld; Th: TMapThing; NX, NY: Integer; out BlockLn: TLine): Boolean;
var
  X, Y, Rad, L, R, B, T, I, OpenTop, OpenBot, FloorZ, CeilZ, DropZ, HereZ: Integer;
  Ln: TLine;
  Other: TMapThing;
  Sub: TSubsector;
  Fx, Fy, Ox, Oy, Orad: Integer;
begin
  Result := False;
  BlockLn := nil;
  if (World = nil) or (Th = nil) then
    Exit;
  X := AsI32(Int64(NX) * FRACUNIT);
  Y := AsI32(Int64(NY) * FRACUNIT);
  Rad := Th.Radius;
  if Rad < 8 * FRACUNIT then
    Rad := 16 * FRACUNIT;
  L := AsI32(Int64(X) - Rad);
  R := AsI32(Int64(X) + Rad);
  B := AsI32(Int64(Y) - Rad);
  T := AsI32(Int64(Y) + Rad);
  Sub := World.PointInSubsector(X, Y);
  if (Sub = nil) or (Sub.Sector = nil) then
    Exit;
  FloorZ := Sub.Sector.FloorHeight;
  DropZ := FloorZ;
  CeilZ := Sub.Sector.CeilingHeight;
  HereZ := ThingBaseZ(World, Th);
  for I := 0 to World.LineCount - 1 do
  begin
    Ln := World.LineAt(I);
    if BoxMiss(L, R, B, T, Ln) then
      Continue;
    if LineBlocksBox(L, R, B, T, Ln) <> -1 then
      Continue;
    if (Ln.BackSector = nil) or (Ln.FrontSector = nil) then
    begin
      BlockLn := Ln;
      Exit;
    end;
    if (Ln.Flags and ML_BLOCKING) <> 0 then
    begin
      BlockLn := Ln;
      Exit;
    end;
    if (Ln.Flags and ML_BLOCKMONSTERS) <> 0 then
    begin
      BlockLn := Ln;
      Exit;
    end;
    Gap(Ln, OpenTop, OpenBot);
    if OpenTop < CeilZ then
      CeilZ := OpenTop;
    if OpenBot > FloorZ then
      FloorZ := OpenBot;
    if Ln.FrontSector.FloorHeight < Ln.BackSector.FloorHeight then
    begin
      if Ln.FrontSector.FloorHeight < DropZ then
        DropZ := Ln.FrontSector.FloorHeight;
    end
    else if Ln.BackSector.FloorHeight < DropZ then
      DropZ := Ln.BackSector.FloorHeight;
  end;
  if CeilZ - FloorZ < BodyHeight(Th) then
    Exit;
  if AsI32(Int64(FloorZ) - HereZ) > MAXSTEP then
    Exit;
  if (not Th.Floats) and (AsI32(Int64(FloorZ) - DropZ) > MAXSTEP) then
    Exit;
  for I := 0 to World.ThingCount - 1 do
  begin
    Other := World.ThingAt(I);
    if (Other = nil) or (Other = Th) or Other.Dead or ((Other.ActorFlags and MF_SOLID) = 0) then
      Continue;
    Ox := ThingFixedX(Other);
    Oy := ThingFixedY(Other);
    Orad := Other.Radius;
    if Orad < FRACUNIT then
      Orad := 16 * FRACUNIT;
    Fx := AsI32(Int64(X) - Ox);
    Fy := AsI32(Int64(Y) - Oy);
    if (Abs(Fx) < Rad + Orad) and (Abs(Fy) < Rad + Orad) then
      Exit;
  end;
  Result := True;
end;

end.
