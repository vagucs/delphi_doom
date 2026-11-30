unit Doom.Enemy;

{
  DOOM generic portado do python_doom para Delphi FireMonkey.

  Por Wagner Nunes da Silva

  vagucs@bol.com.br
  vagucs@vagucs.com.br
  vagucs@gmail.com

  www.vagucs.com.br

  Monstros olham, perseguem, atacam e soltam misseis, como doom/enemy.py.
}

interface

uses
  Doom.World, Doom.Player, Doom.Specials;

type
  TSightTrace = record
    X: Integer;
    Y: Integer;
    Dx: Integer;
    Dy: Integer;
    T2X: Integer;
    T2Y: Integer;
    Z: Integer;
    Top: Integer;
    Bottom: Integer;
  end;

  TEnemies = class
  public
    constructor Create(AWorld: TWorld; APlayer: TPlayer; ASpecials: TSpecials; NoMonsters: Boolean = False);
    destructor Destroy; override;
    procedure Tick(Heard: Boolean);
    procedure ApplyPain(Th: TMapThing);
    procedure ApplyDeath(Th: TMapThing);
    function FloorZ(Th: TMapThing): Integer;
  private
    FWorld: TWorld;
    FNoMonsters: Boolean;
    FPlayer: TPlayer;
    FSpecials: TSpecials;
    FHeardNow: Boolean;
    FTime: Integer;
    FGen: Integer;
    FSightGen: Integer;
    FUsed: Boolean;
    FSpechit: Boolean;
    FHitN: Integer;
    FHits: array[0..31] of TLine;
    FVisit: array of Integer;
    FBlocks: array of Integer;
    FHeard: array of Boolean;
    procedure Drift(Th: TMapThing);
    procedure Fall(Th: TMapThing);
    function Rnd: Integer;
    procedure Hear(Th: TMapThing; const Name: string);
    function Profile(Ed: Integer; out Speed, Kind: Integer; out Floats: Boolean): Boolean;
    procedure Arm;
    function PlayerX: Integer;
    function PlayerY: Integer;
    function Degrees(X1, Y1, X2, Y2: Integer): Integer;
    function BamOf(Deg: Integer): Cardinal;
    function Dist(X1, Y1, X2, Y2: Integer): Integer;
    function Behind(Face, Target: Integer): Boolean;
    function Sight(X1, Y1, X2, Y2: Integer): Boolean;
    function LookSight(Th: TMapThing): Boolean;
    function CrossSightSub(Num: Integer; var St: TSightTrace): Boolean;
    function CrossSightBsp(BspNum: Integer; var St: TSightTrace): Boolean;
    function Sees(Th: TMapThing): Boolean;
    function InMelee(Th: TMapThing): Boolean;
    function TargetMelee(Th: TMapThing): Boolean;
    function HitLine(X1, Y1, X2, Y2: Integer; Ln: TLine; out Along: Integer): Boolean;
    function InThingBlocks(X, Y, Radius, Ox, Oy: Integer): Boolean;
    function Blocked(Th: TMapThing; NX, NY: Integer; out Hit: TLine): Boolean;
    function TryStep(Th: TMapThing; NX, NY: Integer): Boolean;
    procedure Wake(Th: TMapThing);
    procedure Look(Th: TMapThing; Heard: Boolean);
    function Acquire(Th: TMapThing): Boolean;
    procedure SeedThinkers;
    procedure Idle(Th: TMapThing);
    procedure Chase(Th: TMapThing);
    procedure Attack(Th: TMapThing);
    procedure LaunchSkull(Th: TMapThing);
    procedure FaceSkull(Th: TMapThing);
    procedure FlySkull(Th: TMapThing);
    procedure NewDir(Th: TMapThing);
    procedure Hitscan(Th: TMapThing; Pellets: Integer);
    procedure SpawnBall(Th: TMapThing; const Sprite: string; Speed, Dmg, Spread: Integer; BamExtra: Integer = 0);
    procedure TickMissile(Th: TMapThing);
    procedure AdvanceDeath(Th: TMapThing);
    procedure Alert;
    procedure Flood(Sec: TSector; Blocks: Integer);
    procedure SetState(Th: TMapThing; State: Integer);
    procedure RunAction(Th: TMapThing; Action: Integer);
    function SeesThing(From, ToTh: TMapThing): Boolean;
    procedure Blast(Victim, Spot: TMapThing; Amount: Integer);
    procedure RadiusAttack(Spot: TMapThing; Damage: Integer);
    procedure EnterAttack(Th: TMapThing);
  end;

function MassOf(Ed: Integer): Integer;

var
  LiveEnemies: TEnemies;

implementation

uses
  System.Math, Doom.Compat, Doom.Tables, Doom.Sound, Doom.Rng, Doom.States, Doom.Attack, Doom.Render;

const
  XS: array[0..7] of Integer = (65536, 47000, 0, -47000, -65536, -47000, 0, 47000);
  YS: array[0..7] of Integer = (0, 47000, 65536, 47000, 0, -47000, -65536, -47000);
  OPP: array[0..8] of Integer = (4, 5, 6, 7, 0, 1, 2, 3, 8);
  FACE: array[0..7] of Integer = (0, 45, 90, 135, 180, 225, 270, 315);
  NODIR = 8;

constructor TEnemies.Create(AWorld: TWorld; APlayer: TPlayer; ASpecials: TSpecials; NoMonsters: Boolean);
begin
  inherited Create;
  FWorld := AWorld;
  FPlayer := APlayer;
  FSpecials := ASpecials;
  FNoMonsters := NoMonsters;
  LiveEnemies := Self;
  ResetGameRandom;
  Arm;
end;

destructor TEnemies.Destroy;
begin
  if LiveEnemies = Self then
    LiveEnemies := nil;
  inherited Destroy;
end;

function TEnemies.Rnd: Integer;
begin
  Result := GameRandom;
end;

function TEnemies.FloorZ(Th: TMapThing): Integer;
var
  Sub: TSubsector;
begin
  if (Th <> nil) and Th.HasZ then
    Exit(Th.Z);
  Result := 0;
  if (Th = nil) or (FWorld = nil) then
    Exit;
  Sub := FWorld.PointInSubsector(AsI32(Int64(Th.X) * 65536 + Th.XFrac),
    AsI32(Int64(Th.Y) * 65536 + Th.YFrac));
  if (Sub <> nil) and (Sub.Sector <> nil) then
    Result := Sub.Sector.FloorHeight;
end;

function SpawnTics(Ed: Integer): Integer;
begin
  case Ed of
    8, 10, 12, 14, 15, 17, 18, 19, 20, 21, 22, 24, 25, 27, 28, 30, 31, 32, 33, 34, 35,
    37, 43, 47, 48, 50, 51, 52, 53, 54, 59, 60, 61, 62, 72, 73, 74, 75, 76, 77, 78, 79,
    80, 81, 82, 87, 88, 2001, 2002, 2003, 2004, 2005, 2006, 2007, 2008, 2010, 2011, 2012,
    2023, 2025, 2028, 2046, 2047, 2048, 2049:
      Result := -1;
    44, 45, 46, 55, 56, 57, 70, 85, 86:
      Result := 4;
    23, 26, 29, 41, 42, 83, 2013, 2014, 2015, 2018, 2019, 2022, 2024, 2026, 2035, 2045:
      Result := 6;
    5, 6, 13, 38, 39, 40, 49, 63, 7, 9, 16, 58, 64, 65, 66, 68, 69, 71, 84, 89,
    3001, 3002, 3003, 3004, 3005, 3006:
      Result := 10;
    36:
      Result := 14;
    67:
      Result := 15;
  else
    Result := -999;
  end;
end;

function RunPeriod(Ed: Integer): Integer;
begin
  case Ed of
    3004:
      Result := 4;
    58, 64, 66, 3002:
      Result := 2;
    3006:
      Result := 6;
    68:
      Result := 20;
    67:
      Result := 4;
    89:
      Result := 181;
  else
    Result := 3;
  end;
end;

function StandPeriod(Ed: Integer): Integer;
begin
  if Ed = 67 then
    Result := 15
  else
    Result := 10;
end;

procedure TEnemies.Hear(Th: TMapThing; const Name: string);
begin
  if (Th = nil) or (FPlayer = nil) or (Name = '') then
    Exit;
  PlaySfxAt(Name, AsI32(Int64(Th.X) * 65536), AsI32(Int64(Th.Y) * 65536), FPlayer.X, FPlayer.Y);
end;

function TEnemies.Profile(Ed: Integer; out Speed, Kind: Integer; out Floats: Boolean): Boolean;
begin
  Result := True;
  Floats := False;
  Speed := 8;
  Kind := 0;
  case Ed of
    3004, 84: Kind := 0;
    9: Kind := 1;
    65: Kind := 2;
    3001: Kind := 3;
    3002: begin Kind := 4; Speed := 10; end;
    58: begin Kind := 4; Speed := 10; Floats := False; end;
    3003, 69: Kind := 5;
    3005: begin Kind := 6; Floats := True; end;
    3006: begin Kind := 7; Floats := True; end;
    16: begin Kind := 8; Speed := 16; end;
    7: begin Kind := 9; Speed := 12; end;
    68: Kind := 2;
    66: Kind := 5;
    67: Kind := 10;
    64: begin Kind := 0; Speed := 15; end;
    71: begin Kind := 6; Floats := True; end;
  else
    Result := False;
  end;
end;

procedure TEnemies.Arm;
var
  I, Speed, Kind, Frame, Height, Flags, Radius, Hp: Integer;
  Th: TMapThing;
  Floats: Boolean;
  Spr: string;
begin
  if FWorld = nil then
    Exit;
  for I := 0 to FWorld.ThingCount - 1 do
  begin
    Th := FWorld.ThingAt(I);
    if (Th = nil) or Th.Dead or (Th.Health <= 0) then
      Continue;
    if (FPlayer <> nil) and not FPlayer.Accepts(Th.Options) then
      Continue;
    if not Profile(Th.ThingType, Speed, Kind, Floats) then
      Continue;
    if ThingInfo(Th.ThingType, Spr, Frame, Height, Flags, Radius, Hp) then
    begin
      Th.Radius := Radius;
      Th.BodyHeight := Height;
      Th.Health := Hp;
      Th.ActorFlags := Flags;
    end;
    if FNoMonsters then
    begin
      Th.FrameUse := -2;
      Th.Dead := True;
      Th.Health := 0;
      Th.Ai := 0;
      Continue;
    end;
    Th.Ai := 1;
    Th.Speed := Speed;
    Th.Kind := Kind;
    Th.Floats := Floats;
    Th.MoveDir := 0;
    Th.Reaction := 8;
    Th.JustAttacked := False;
    Th.Ambush := (Th.Options and 8) <> 0;
    Th.FrameUse := 0;
    Th.State := SpawnStateOf(Th.ThingType);
    Th.Tics := StandPeriod(Th.ThingType);
  end;
  SeedThinkers;
end;

procedure TEnemies.SeedThinkers;
var
  I, St, Speed, Kind: Integer;
  Th: TMapThing;
  Floats, GotPlayer: Boolean;
begin
  if FWorld = nil then
    Exit;
  GotPlayer := False;
  ResetGameRandom;
  for I := 0 to FWorld.ThingCount - 1 do
  begin
    Th := FWorld.ThingAt(I);
    if (Th = nil) or (Th.ThingType = 11) then
      Continue;
    if (Th.ThingType >= 1) and (Th.ThingType <= 4) then
    begin
      if (Th.ThingType = 1) and not GotPlayer then
      begin
        GotPlayer := True;
        Rnd;
      end;
      Continue;
    end;
    if (FPlayer <> nil) and not FPlayer.Accepts(Th.Options) then
      Continue;
    St := SpawnTics(Th.ThingType);
    if St < -1 then
      Continue;
    if FNoMonsters and Profile(Th.ThingType, Speed, Kind, Floats) then
      Continue;
    Th.LastLook := Rnd mod 4;
    if (St > 0) and (Th.Ai = 1) then
      Th.Tics := 1 + (Rnd mod St)
    else if St > 0 then
      Rnd;
  end;
end;

function TEnemies.PlayerX: Integer;
begin
  if FPlayer = nil then
    Result := 0
  else
    Result := SHar32(FPlayer.X, 16);
end;

function TEnemies.PlayerY: Integer;
begin
  if FPlayer = nil then
    Result := 0
  else
    Result := SHar32(FPlayer.Y, 16);
end;

function TEnemies.Degrees(X1, Y1, X2, Y2: Integer): Integer;
begin
  Result := Round(ArcTan2(Y2 - Y1, X2 - X1) * (180 / Pi));
  if Result < 0 then
    Inc(Result, 360);
end;

function TEnemies.BamOf(Deg: Integer): Cardinal;
begin
  Result := AsU32(Int64(Deg) * $40000000 div 90);
end;

function TEnemies.Dist(X1, Y1, X2, Y2: Integer): Integer;
var
  Dx, Dy: Integer;
begin
  Dx := Abs(X2 - X1);
  Dy := Abs(Y2 - Y1);
  if Dx < Dy then
    Result := Dx + Dy - (Dx shr 1)
  else
    Result := Dx + Dy - (Dy shr 1);
end;

function TEnemies.Behind(Face, Target: Integer): Boolean;
var
  D: Integer;
begin
  D := (Target - Face) mod 360;
  if D < 0 then
    Inc(D, 360);
  Result := (D > 90) and (D < 270);
end;

function TEnemies.HitLine(X1, Y1, X2, Y2: Integer; Ln: TLine; out Along: Integer): Boolean;
var
  Ax, Ay, Bx, By, Cx, Cy, Dx, Dy, Den, Tee, Uu: Int64;
begin
  Result := False;
  Along := 0;
  if (Ln = nil) or (Ln.V1 = nil) or (Ln.V2 = nil) then
    Exit;
  Ax := SHar32(X1, 16);
  Ay := SHar32(Y1, 16);
  Bx := SHar32(X2, 16);
  By := SHar32(Y2, 16);
  Cx := SHar32(Ln.V1.X, 16);
  Cy := SHar32(Ln.V1.Y, 16);
  Dx := SHar32(Ln.V2.X, 16);
  Dy := SHar32(Ln.V2.Y, 16);
  Den := (Bx - Ax) * (Dy - Cy) - (By - Ay) * (Dx - Cx);
  if Den = 0 then
    Exit;
  Tee := (Cx - Ax) * (Dy - Cy) - (Cy - Ay) * (Dx - Cx);
  Uu := (Cx - Ax) * (By - Ay) - (Cy - Ay) * (Bx - Ax);
  if Den < 0 then
  begin
    Den := -Den;
    Tee := -Tee;
    Uu := -Uu;
  end;
  if (Tee < 0) or (Tee > Den) or (Uu < 0) or (Uu > Den) then
    Exit;
  Along := Integer((Tee * 65536) div Den);
  Result := True;
end;

function MissileBlocked(Ln: TLine; AtZ: Integer): Boolean;
var
  Top, Bot: Integer;
begin
  Result := True;
  if (Ln = nil) or (Ln.FrontSector = nil) or (Ln.BackSector = nil) then
    Exit;
  if Ln.FrontSector.CeilingHeight < Ln.BackSector.CeilingHeight then
    Top := Ln.FrontSector.CeilingHeight
  else
    Top := Ln.BackSector.CeilingHeight;
  if Ln.FrontSector.FloorHeight > Ln.BackSector.FloorHeight then
    Bot := Ln.FrontSector.FloorHeight
  else
    Bot := Ln.BackSector.FloorHeight;
  Result := (AtZ <= Bot) or (AtZ + 8 * 65536 >= Top);
end;

function OpenHeight(Ln: TLine): Integer;
var
  Top, Bot: Integer;
begin
  Result := 0;
  if (Ln = nil) or (Ln.FrontSector = nil) or (Ln.BackSector = nil) then
    Exit;
  if Ln.FrontSector.CeilingHeight < Ln.BackSector.CeilingHeight then
    Top := Ln.FrontSector.CeilingHeight
  else
    Top := Ln.BackSector.CeilingHeight;
  if Ln.FrontSector.FloorHeight > Ln.BackSector.FloorHeight then
    Bot := Ln.FrontSector.FloorHeight
  else
    Bot := Ln.BackSector.FloorHeight;
  Result := AsI32(Int64(Top) - Bot);
end;

function Sar64(N: Int64; Bits: Integer): Int64;
begin
  if Bits <= 0 then
    Exit(N);
  if N >= 0 then
    Result := N shr Bits
  else
    Result := -(((-N) + (Int64(1) shl Bits) - 1) shr Bits);
end;

function SightSide(X, Y, Lx, Ly, Ldx, Ldy: Integer): Integer;
var
  Dx, Dy, Left, Right: Int64;
begin
  if Ldx = 0 then
  begin
    if X = Lx then
      Exit(2);
    if X <= Lx then
    begin
      if Ldy > 0 then
        Exit(1)
      else
        Exit(0);
    end;
    if Ldy < 0 then
      Exit(1)
    else
      Exit(0);
  end;
  if Ldy = 0 then
  begin
    if X = Ly then
      Exit(2);
    if Y <= Ly then
    begin
      if Ldx < 0 then
        Exit(1)
      else
        Exit(0);
    end;
    if Ldx > 0 then
      Exit(1)
    else
      Exit(0);
  end;
  Dx := Sar64(Int64(X) - Lx, 16);
  Dy := Sar64(Int64(Y) - Ly, 16);
  Left := Sar64(Ldy, 16) * Dx;
  Right := Dy * Sar64(Ldx, 16);
  if Right < Left then
    Exit(0);
  if Left = Right then
    Exit(2);
  Result := 1;
end;

function SightFrac(LineX, LineY, LineDx, LineDy, TraceX, TraceY, TraceDx, TraceDy: Integer): Integer;
var
  Den, Num: Integer;
begin
  Den := AsI32(Int64(FixedMul(Integer(Sar64(LineDy, 8)), TraceDx)) -
    FixedMul(Integer(Sar64(LineDx, 8)), TraceDy));
  if Den = 0 then
    Exit(0);
  Num := AsI32(Int64(FixedMul(Integer(Sar64(Int64(LineX) - TraceX, 8)), LineDy)) +
    FixedMul(Integer(Sar64(Int64(TraceY) - LineY, 8)), LineDx));
  Result := FixedDiv(Num, Den);
end;

function TEnemies.Sight(X1, Y1, X2, Y2: Integer): Boolean;
var
  I, Along: Integer;
  Ln: TLine;
  A, B, C, D: Integer;
  SubA, SubB: TSubsector;
begin
  Result := True;
  if FWorld = nil then
    Exit;
  A := AsI32(Int64(X1) * 65536);
  B := AsI32(Int64(Y1) * 65536);
  C := AsI32(Int64(X2) * 65536);
  D := AsI32(Int64(Y2) * 65536);
  SubA := FWorld.PointInSubsector(A, B);
  SubB := FWorld.PointInSubsector(C, D);
  if (SubA <> nil) and (SubB <> nil) then
  begin
    if FWorld.Rejects(SubA.Sector, SubB.Sector) then
      Exit(False);
    if SubA.Sector = SubB.Sector then
      Exit(True);
  end;
  for I := 0 to FWorld.LineCount - 1 do
  begin
    Ln := FWorld.LineAt(I);
    if OpenHeight(Ln) > 0 then
      Continue;
    if not HitLine(A, B, C, D, Ln, Along) then
      Continue;
    if (Along > 1024) and (Along < 65536 - 1024) then
      Exit(False);
  end;
end;

function TEnemies.CrossSightSub(Num: Integer; var St: TSightTrace): Boolean;
var
  Sub: TSubsector;
  I, SegI, S1, S2, Ldx, Ldy, OpenTop, OpenBot, Frac, Slope: Integer;
  Seg: TSeg;
  Ln: TLine;
  Front, Back: TSector;
begin
  Result := True;
  if (FWorld = nil) or (FWorld.SubsectorCount = 0) then
    Exit;
  if (Num < 0) or (Num >= FWorld.SubsectorCount) then
    Num := 0;
  Sub := FWorld.SubsectorAt(Num);
  if Sub = nil then
    Exit;
  SegI := Sub.FirstLine;
  for I := 0 to Sub.NumLines - 1 do
  begin
    Seg := FWorld.SegAt(SegI);
    Inc(SegI);
    if (Seg = nil) or (Seg.LineDef = nil) or (Seg.LineDef.V1 = nil) or (Seg.LineDef.V2 = nil) then
      Continue;
    Ln := Seg.LineDef;
    if Ln.SightMark = FSightGen then
      Continue;
    Ln.SightMark := FSightGen;
    S1 := SightSide(Ln.V1.X, Ln.V1.Y, St.X, St.Y, St.Dx, St.Dy);
    S2 := SightSide(Ln.V2.X, Ln.V2.Y, St.X, St.Y, St.Dx, St.Dy);
    if S1 = S2 then
      Continue;
    Ldx := Ln.Dx;
    Ldy := Ln.Dy;
    S1 := SightSide(St.X, St.Y, Ln.V1.X, Ln.V1.Y, Ldx, Ldy);
    S2 := SightSide(St.T2X, St.T2Y, Ln.V1.X, Ln.V1.Y, Ldx, Ldy);
    if S1 = S2 then
      Continue;
    if (Ln.BackSector = nil) or ((Ln.Flags and 4) = 0) then
      Exit(False);
    Front := Seg.FrontSector;
    Back := Seg.BackSector;
    if (Front = nil) or (Back = nil) then
      Exit(False);
    if (Front.FloorHeight = Back.FloorHeight) and (Front.CeilingHeight = Back.CeilingHeight) then
      Continue;
    if Front.CeilingHeight < Back.CeilingHeight then
      OpenTop := Front.CeilingHeight
    else
      OpenTop := Back.CeilingHeight;
    if Front.FloorHeight > Back.FloorHeight then
      OpenBot := Front.FloorHeight
    else
      OpenBot := Back.FloorHeight;
    if OpenBot >= OpenTop then
      Exit(False);
    Frac := SightFrac(Ln.V1.X, Ln.V1.Y, Ldx, Ldy, St.X, St.Y, St.Dx, St.Dy);
    if Front.FloorHeight <> Back.FloorHeight then
    begin
      Slope := FixedDiv(AsI32(Int64(OpenBot) - St.Z), Frac);
      if Slope > St.Bottom then
        St.Bottom := Slope;
    end;
    if Front.CeilingHeight <> Back.CeilingHeight then
    begin
      Slope := FixedDiv(AsI32(Int64(OpenTop) - St.Z), Frac);
      if Slope < St.Top then
        St.Top := Slope;
    end;
    if St.Top <= St.Bottom then
      Exit(False);
  end;
end;

function TEnemies.CrossSightBsp(BspNum: Integer; var St: TSightTrace): Boolean;
var
  Nd: TNode;
  Side, Other: Integer;
begin
  if (BspNum and $8000) <> 0 then
  begin
    if (BspNum and $FFFF) = $FFFF then
      Exit(CrossSightSub(0, St));
    Exit(CrossSightSub(BspNum and $7FFF, St));
  end;
  if (FWorld = nil) or (BspNum < 0) or (BspNum >= FWorld.NumNodes) then
    Exit(True);
  Nd := FWorld.NodeAt(BspNum);
  if Nd = nil then
    Exit(True);
  Side := SightSide(St.X, St.Y, Nd.X, Nd.Y, Nd.Dx, Nd.Dy);
  if Side = 2 then
    Side := 0;
  if not CrossSightBsp(Nd.Children[Side], St) then
    Exit(False);
  Other := SightSide(St.T2X, St.T2Y, Nd.X, Nd.Y, Nd.Dx, Nd.Dy);
  if Side = Other then
    Exit(True);
  Result := CrossSightBsp(Nd.Children[Side xor 1], St);
end;

function TEnemies.LookSight(Th: TMapThing): Boolean;
var
  SubA, SubB: TSubsector;
  Mx, My, Mz, Mh, Eye: Integer;
  St: TSightTrace;
begin
  Result := False;
  if (Th = nil) or (FPlayer = nil) or (FWorld = nil) then
    Exit;
  Mx := AsI32(Int64(Th.X) * 65536 + Th.XFrac);
  My := AsI32(Int64(Th.Y) * 65536 + Th.YFrac);
  SubA := FWorld.PointInSubsector(Mx, My);
  SubB := FWorld.PointInSubsector(FPlayer.X, FPlayer.Y);
  if (SubA = nil) or (SubB = nil) or (SubA.Sector = nil) or (SubB.Sector = nil) then
    Exit;
  if FWorld.Rejects(SubA.Sector, SubB.Sector) then
    Exit;
  if Th.HasZ then
    Mz := Th.Z
  else
    Mz := SubA.Sector.FloorHeight;
  Mh := Th.BodyHeight;
  if Mh <= 0 then
    Mh := 56 * 65536;
  Eye := AsI32(Int64(Mz) + Mh - (Mh shr 2));
  St.X := Mx;
  St.Y := My;
  St.Dx := AsI32(Int64(FPlayer.X) - Mx);
  St.Dy := AsI32(Int64(FPlayer.Y) - My);
  St.T2X := FPlayer.X;
  St.T2Y := FPlayer.Y;
  St.Z := Eye;
  St.Top := AsI32(Int64(FPlayer.Z) + 56 * 65536 - Eye);
  St.Bottom := AsI32(Int64(FPlayer.Z) - Eye);
  Inc(FSightGen);
  if FSightGen = 0 then
    Inc(FSightGen);
  if FWorld.NumNodes = 0 then
    Result := CrossSightSub(0, St)
  else
    Result := CrossSightBsp(FWorld.NumNodes - 1, St);
end;

function TEnemies.InMelee(Th: TMapThing): Boolean;
var
  Dx, Dy, Dist: Int64;
begin
  Result := False;
  if (Th = nil) or (FPlayer = nil) then
    Exit;
  Dx := Int64(FPlayer.X) - (Int64(Th.X) * 65536 + Th.XFrac);
  Dy := Int64(FPlayer.Y) - (Int64(Th.Y) * 65536 + Th.YFrac);
  if Dx < 0 then
    Dx := -Dx;
  if Dy < 0 then
    Dy := -Dy;
  if Dx < Dy then
    Dist := Dx + Dy - (Dx shr 1)
  else
    Dist := Dx + Dy - (Dy shr 1);
  // MELEERANGE - 20 + raio do jogador (16).
  Result := Dist < Int64(60 * 65536);
end;

function TEnemies.TargetMelee(Th: TMapThing): Boolean;
var
  Other: TMapThing;
  Dx, Dy, Dist: Int64;
  Rad: Integer;
begin
  Result := False;
  if (Th = nil) or (Th.Target = nil) or Th.Target.Dead or (Th.Target.Health <= 0) then
    Exit;
  if MeleeStateOf(Th.ThingType) <= 0 then
    Exit;
  Other := Th.Target;
  Dx := (Int64(Other.X) * 65536 + Other.XFrac) - (Int64(Th.X) * 65536 + Th.XFrac);
  Dy := (Int64(Other.Y) * 65536 + Other.YFrac) - (Int64(Th.Y) * 65536 + Th.YFrac);
  if Dx < 0 then
    Dx := -Dx;
  if Dy < 0 then
    Dy := -Dy;
  if Dx < Dy then
    Dist := Dx + Dy - (Dx shr 1)
  else
    Dist := Dx + Dy - (Dy shr 1);
  Rad := Other.Radius;
  if Rad <= 0 then
    Rad := 20 * 65536;
  if Dist >= Int64(44 * 65536) + Rad then
    Exit;
  Result := SeesThing(Th, Other);
end;

function TEnemies.Sees(Th: TMapThing): Boolean;
var
  Px, Py, Far: Integer;
  Delta: Cardinal;
begin
  Result := False;
  if (Th = nil) or (FPlayer = nil) or (FPlayer.Health <= 0) then
    Exit;
  Px := PlayerX;
  Py := PlayerY;
  if not LookSight(Th) then
    Exit;
  Far := Dist(Th.X, Th.Y, Px, Py);
  Delta := AsU32(Int64(AngleTo(AsI32(Int64(Th.X) * 65536), AsI32(Int64(Th.Y) * 65536),
    FPlayer.X, FPlayer.Y)) - BamOf(Th.Angle));
  if (Delta > Cardinal($40000000)) and (Delta < Cardinal($C0000000)) and (Far > 64) then
    Exit;
  Result := True;
end;

function BodyHits(NX, NY, Rad: Integer; Ln: TLine): Boolean;
var
  Ax, Ay, Bx, By, Vx, Vy, Wx, Wy, Den, Tee: Int64;
begin
  Result := False;
  if (Ln = nil) or (Ln.V1 = nil) or (Ln.V2 = nil) or (Rad <= 0) then
    Exit;
  Ax := SHar32(Ln.V1.X, 16);
  Ay := SHar32(Ln.V1.Y, 16);
  Bx := SHar32(Ln.V2.X, 16);
  By := SHar32(Ln.V2.Y, 16);
  if (Int64(NX) + Rad < Ax) and (Int64(NX) + Rad < Bx) then
    Exit;
  if (Int64(NX) - Rad > Ax) and (Int64(NX) - Rad > Bx) then
    Exit;
  if (Int64(NY) + Rad < Ay) and (Int64(NY) + Rad < By) then
    Exit;
  if (Int64(NY) - Rad > Ay) and (Int64(NY) - Rad > By) then
    Exit;
  Vx := Bx - Ax;
  Vy := By - Ay;
  Den := Vx * Vx + Vy * Vy;
  if Den <= 0 then
    Exit;
  Tee := (Int64(NX) - Ax) * Vx + (Int64(NY) - Ay) * Vy;
  if Tee <= 0 then
  begin
    Wx := Ax;
    Wy := Ay;
  end
  else if Tee >= Den then
  begin
    Wx := Bx;
    Wy := By;
  end
  else
  begin
    Wx := Ax + (Tee * Vx) div Den;
    Wy := Ay + (Tee * Vy) div Den;
  end;
  Wx := Wx - NX;
  Wy := Wy - NY;
  Result := Wx * Wx + Wy * Wy < Int64(Rad) * Rad;
end;

function BoxStraddles(Cx, Cy, Rad: Integer; Ln: TLine): Boolean;
var
  L, R, B, T, P1, P2, Dx, Dy: Integer;
begin
  Result := False;
  if (Ln = nil) or (Ln.V1 = nil) or (Rad <= 0) then
    Exit;
  L := AsI32(Int64(Cx) - Rad);
  R := AsI32(Int64(Cx) + Rad);
  B := AsI32(Int64(Cy) - Rad);
  T := AsI32(Int64(Cy) + Rad);
  if (R <= Ln.BBox[0]) or (L >= Ln.BBox[1]) or (T <= Ln.BBox[2]) or (B >= Ln.BBox[3]) then
    Exit;
  if Ln.Dx = 0 then
  begin
    P1 := Ord(R < Ln.V1.X);
    P2 := Ord(L < Ln.V1.X);
    if Ln.Dy < 0 then
    begin
      P1 := P1 xor 1;
      P2 := P2 xor 1;
    end;
  end
  else if Ln.Dy = 0 then
  begin
    P1 := Ord(T > Ln.V1.Y);
    P2 := Ord(B > Ln.V1.Y);
    if Ln.Dx < 0 then
    begin
      P1 := P1 xor 1;
      P2 := P2 xor 1;
    end;
  end
  else
  begin
    if (Ln.Dy > 0) = (Ln.Dx > 0) then
    begin
      Dx := AsI32(Int64(L) - Ln.V1.X);
      Dy := AsI32(Int64(T) - Ln.V1.Y);
      if FixedMul(Dy, SHar32(Ln.Dx, 16)) < FixedMul(SHar32(Ln.Dy, 16), Dx) then
        P1 := 0
      else
        P1 := 1;
      Dx := AsI32(Int64(R) - Ln.V1.X);
      Dy := AsI32(Int64(B) - Ln.V1.Y);
      if FixedMul(Dy, SHar32(Ln.Dx, 16)) < FixedMul(SHar32(Ln.Dy, 16), Dx) then
        P2 := 0
      else
        P2 := 1;
    end
    else
    begin
      Dx := AsI32(Int64(R) - Ln.V1.X);
      Dy := AsI32(Int64(T) - Ln.V1.Y);
      if FixedMul(Dy, SHar32(Ln.Dx, 16)) < FixedMul(SHar32(Ln.Dy, 16), Dx) then
        P1 := 0
      else
        P1 := 1;
      Dx := AsI32(Int64(L) - Ln.V1.X);
      Dy := AsI32(Int64(B) - Ln.V1.Y);
      if FixedMul(Dy, SHar32(Ln.Dx, 16)) < FixedMul(SHar32(Ln.Dy, 16), Dx) then
        P2 := 0
      else
        P2 := 1;
    end;
  end;
  Result := P1 <> P2;
end;

function TEnemies.InThingBlocks(X, Y, Radius, Ox, Oy: Integer): Boolean;
var
  Xl, Yl, Xh, Yh, Bx, By: Integer;
begin
  // P_CheckPosition walks the blocks that cover the mover box plus MAXRADIUS.
  // A centre past the raw 32-unit edge can still share that block.
  if (FWorld = nil) or not FWorld.MapBlock(X, Y, Bx, By) then
    Exit(True);
  FWorld.MapBlock(AsI32(Int64(X) - Radius - 32 * 65536),
    AsI32(Int64(Y) - Radius - 32 * 65536), Xl, Yl);
  FWorld.MapBlock(AsI32(Int64(X) + Radius + 32 * 65536),
    AsI32(Int64(Y) + Radius + 32 * 65536), Xh, Yh);
  FWorld.MapBlock(Ox, Oy, Bx, By);
  Result := (Bx >= Xl) and (Bx <= Xh) and (By >= Yl) and (By <= Yh);
end;

function TEnemies.Blocked(Th: TMapThing; NX, NY: Integer; out Hit: TLine): Boolean;
var
  I, Along, Rad, H: Integer;
  Ln: TLine;
  Sub, Old: TSubsector;
  Other: TMapThing;
  A, B, C, D: Integer;
  Walk: TBoxWalk;
  Busy: Boolean;
begin
  Result := True;
  Hit := nil;
  FSpechit := False;
  FHitN := 0;
  if (Th = nil) or (FWorld = nil) then
    Exit;
  Rad := Th.Radius shr 16;
  if Rad < 8 then
    Rad := 16;
  H := Th.BodyHeight;
  if H <= 0 then
    H := 56 * 65536;
  if Th.StepDir >= 0 then
  begin
    A := AsI32(Int64(Th.X) * 65536 + Th.XFrac);
    B := AsI32(Int64(Th.Y) * 65536 + Th.YFrac);
    C := AsI32(Int64(NX) * 65536 + Th.StepFX);
    D := AsI32(Int64(NY) * 65536 + Th.StepFY);
  end
  else
  begin
    A := AsI32(Int64(Th.X) * 65536);
    B := AsI32(Int64(Th.Y) * 65536);
    C := AsI32(Int64(NX) * 65536);
    D := AsI32(Int64(NY) * 65536);
  end;
  // PIT_CheckThing against the player, who is not in the thing list. Map units
  // called a gap of exactly 36 clear when the fractions still overlapped.
  if (FPlayer <> nil) and (FPlayer.Health > 0) and
    (Abs(Int64(C) - FPlayer.X) < Int64(Th.Radius) + 16 * 65536) and
    (Abs(Int64(D) - FPlayer.Y) < Int64(Th.Radius) + 16 * 65536) then
    Exit;
  Busy := False;
  for I := 0 to FWorld.ThingCount - 1 do
  begin
    Other := FWorld.ThingAt(I);
    if (Other = nil) or (Other = Th) or ((Other.ActorFlags and 2) = 0) then
      Continue;
    // P_CheckPosition only walks blocks within MAXRADIUS of the mover box.
    if not InThingBlocks(C, D, Th.Radius,
      AsI32(Int64(Other.X) * 65536 + Other.XFrac),
      AsI32(Int64(Other.Y) * 65536 + Other.YFrac)) then
      Continue;
    if (Abs(Int64(C) - (Int64(Other.X) * 65536 + Other.XFrac)) < Int64(Th.Radius) + Other.Radius) and
      (Abs(Int64(D) - (Int64(Other.Y) * 65536 + Other.YFrac)) < Int64(Th.Radius) + Other.Radius) then
    begin
      Busy := True;
      Break;
    end;
  end;
  if not Busy then
  begin
    FWorld.StartBoxWalk(Walk, AsI32(Int64(C) - Th.Radius), AsI32(Int64(D) - Th.Radius),
      AsI32(Int64(C) + Th.Radius), AsI32(Int64(D) + Th.Radius));
    while FWorld.NextBoxLine(Walk, Ln) do
    begin
      if not BoxStraddles(C, D, Th.Radius, Ln) then
        Continue;
      // PIT_CheckLine stops the blockmap on a one-sided or blocking line
      // and does not record that line. A low opening still keeps its special.
      if (Ln.BackSector = nil) or ((Ln.Flags and 3) <> 0) then
        Break;
      if (Ln.Special <> 0) and (FHitN <= High(FHits)) then
      begin
        FHits[FHitN] := Ln;
        Inc(FHitN);
        FSpechit := True;
      end;
    end;
  end;
  for I := 0 to FWorld.LineCount - 1 do
  begin
    Ln := FWorld.LineAt(I);
    if not (HitLine(A, B, C, D, Ln, Along) and (Along > 0) and (Along < 65536)) and
      not BodyHits(NX, NY, Rad, Ln) and
      not BoxStraddles(C, D, Th.Radius, Ln) then
      Continue;
    if (Ln.BackSector = nil) or (Ln.FrontSector = nil) or ((Ln.Flags and 3) <> 0) or (OpenHeight(Ln) < H) then
    begin
      Hit := Ln;
      Exit;
    end;
  end;
  Old := FWorld.PointInSubsector(A, B);
  Sub := FWorld.PointInSubsector(C, D);
  if (Sub = nil) or (Sub.Sector = nil) then
    Exit;
  if (Old <> nil) and (Old.Sector <> nil) and not Th.Floats then
  begin
    if Sub.Sector.FloorHeight - Old.Sector.FloorHeight > 24 * 65536 then
      Exit;
    if (Old.Sector.FloorHeight - Sub.Sector.FloorHeight > 24 * 65536) and
      ((Th.ActorFlags and $400) = 0) then
      Exit;
  end;
  if Sub.Sector.CeilingHeight - Sub.Sector.FloorHeight < H then
    Exit;
  if LedgeBlocks(FWorld, Th, NX, NY) then
    Exit;
  for I := 0 to FWorld.ThingCount - 1 do
  begin
    Other := FWorld.ThingAt(I);
    // A corpse stays MF_SOLID until A_Fall. Skipping every Dead thing let an
    // imp walk through a body that vanilla still blocks.
    if (Other = nil) or (Other = Th) then
      Continue;
    if (Other.ActorFlags and 2) = 0 then
      Continue;
    if not InThingBlocks(C, D, Th.Radius,
      AsI32(Int64(Other.X) * 65536 + Other.XFrac),
      AsI32(Int64(Other.Y) * 65536 + Other.YFrac)) then
      Continue;
    // PIT_CheckThing is a square in fixed point. Map units miss a barrel
    // when the step's fraction makes the gap one unit smaller than the radii.
    if (Abs(Int64(C) - (Int64(Other.X) * 65536 + Other.XFrac)) < Int64(Th.Radius) + Other.Radius) and
      (Abs(Int64(D) - (Int64(Other.Y) * 65536 + Other.YFrac)) < Int64(Th.Radius) + Other.Radius) then
    begin
      FSpechit := False;
      FHitN := 0;
      Exit;
    end;
  end;
  Result := False;
end;

function TEnemies.TryStep(Th: TMapThing; NX, NY: Integer): Boolean;
var
  Hit, Ln: TLine;
  Walk: TBoxWalk;
  Cx, Cy, Ox, Oy, I, ZNow: Integer;
begin
  // O jogador nao e um mobj. CanStep so olha a lista de coisas, entao o
  // soldado atravessava o corpo dele e surgia no setor visivel. Blocked
  // reserva o raio do jogador e o vão da linha, que e o que segurava o passo.
  if Blocked(Th, NX, NY, Hit) then
  begin
    Result := False;
    // P_Move clears movedir whenever the failed step touched a special,
    // before trying the door. A special the monster cannot use still
    // counts, so the next search is allowed to pick the opposite way.
    if FSpechit or (FHitN > 0) then
      Th.MoveDir := NODIR;
    if (not FUsed) and (FSpecials <> nil) then
      for I := FHitN - 1 downto 0 do
        if FSpecials.MonsterUse(FHits[I]) then
        begin
          FUsed := True;
          Result := True;
          Break;
        end;
  end
  else
  begin
    Ox := AsI32(Int64(Th.X) * 65536 + Th.XFrac);
    Oy := AsI32(Int64(Th.Y) * 65536 + Th.YFrac);
    ZNow := ThingBaseZ(FWorld, Th);
    Th.X := NX;
    Th.Y := NY;
    if Th.StepDir >= 0 then
    begin
      Th.XFrac := Th.StepFX;
      Th.YFrac := Th.StepFY;
      Th.StepDir := -1;
    end;
    Cx := AsI32(Int64(Th.X) * 65536 + Th.XFrac);
    Cy := AsI32(Int64(Th.Y) * 65536 + Th.YFrac);
    Th.StandZ := BoxFloor(FWorld, Cx, Cy, Th.Radius);
    Th.StandKnown := True;
    if Th.Floats then
    begin
      if ZNow < Th.StandZ then
        ZNow := Th.StandZ;
      Th.HasZ := True;
      Th.Z := ZNow;
    end
    else
    begin
      Th.HasZ := True;
      Th.Z := Th.StandZ;
    end;
    // P_TryMove trips a walk line only when the center changes side.
    if (FSpecials <> nil) and (FWorld <> nil) then
    begin
      FWorld.StartBoxWalk(Walk, AsI32(Int64(Cx) - Th.Radius), AsI32(Int64(Cy) - Th.Radius),
        AsI32(Int64(Cx) + Th.Radius), AsI32(Int64(Cy) + Th.Radius));
      while FWorld.NextBoxLine(Walk, Ln) do
      begin
        if not BoxStraddles(Cx, Cy, Th.Radius, Ln) then
          Continue;
        if (Ln.Special <> 4) and (Ln.Special <> 10) and (Ln.Special <> 88) and
          (Ln.Special <> 39) and (Ln.Special <> 97) and (Ln.Special <> 125) and
          (Ln.Special <> 126) then
          Continue;
        if OnLine(Ox, Oy, Ln) <> OnLine(Cx, Cy, Ln) then
          if FSpecials.MonsterCross(Ln, Th, OnLine(Ox, Oy, Ln)) then
            Break;
      end;
    end;
    Result := True;
  end;
end;

procedure TEnemies.Wake(Th: TMapThing);
begin
  if (Th = nil) or (Th.Ai <> 1) then
    Exit;
  Th.Ai := 2;
  Th.FrameUse := 0;
  case Th.ThingType of
    3004, 9, 65:
      case Rnd mod 3 of
        0: Hear(Th, 'posit1');
        1: Hear(Th, 'posit2');
      else
        Hear(Th, 'posit3');
      end;
    3001:
      if Rnd mod 2 = 0 then
        Hear(Th, 'bgsit1')
      else
        Hear(Th, 'bgsit2');
    84: Hear(Th, 'sssit');
    3002, 58: Hear(Th, 'sgtsit');
    3003: Hear(Th, 'brssit');
  end;
  if SeeStateOf(Th.ThingType) > 0 then
    SetState(Th, SeeStateOf(Th.ThingType));
end;

procedure TEnemies.Look(Th: TMapThing; Heard: Boolean);
var
  Sub: TSubsector;
  Noisy: Boolean;
  Idx: Integer;
begin
  if (FPlayer = nil) or (FPlayer.Health <= 0) then
    Exit;
  Noisy := False;
  if FWorld <> nil then
  begin
    Sub := FWorld.PointInSubsector(AsI32(Int64(Th.X) * 65536), AsI32(Int64(Th.Y) * 65536));
    if (Sub <> nil) and (Sub.Sector <> nil) then
    begin
      Idx := Sub.Sector.Index;
      if (Idx >= 0) and (Idx < Length(FHeard)) and FHeard[Idx] then
        Noisy := True;
    end;
  end;
  // A deaf monster wakes from a gunshot it can see, even when the player
  // stands behind it. The facing test is only for a quiet look.
  if Noisy and (not Th.Ambush or LookSight(Th)) then
    Wake(Th)
  else if Acquire(Th) then
    Wake(Th);
end;

function TEnemies.Acquire(Th: TMapThing): Boolean;
var
  C, Stop, Guard: Integer;
begin
  Result := False;
  if Th = nil then
    Exit;
  C := 0;
  Stop := (Th.LastLook - 1) and 3;
  Guard := 0;
  while Guard < 16 do
  begin
    Inc(Guard);
    if Th.LastLook <> 0 then
    begin
      Th.LastLook := (Th.LastLook + 1) and 3;
      Continue;
    end;
    if (C = 2) or (Th.LastLook = Stop) then
      Exit;
    Inc(C);
    if not Sees(Th) then
    begin
      Th.LastLook := (Th.LastLook + 1) and 3;
      Continue;
    end;
    Result := True;
    Exit;
  end;
end;

procedure TEnemies.Idle(Th: TMapThing);
var
  Dur: Integer;
begin
  if (Th.ThingType = 3005) or (Th.ThingType = 71) then
  begin
    Th.FrameUse := 0;
    Exit;
  end;
  if Th.ThingType = 67 then
    Dur := 15
  else
    Dur := 10;
  if Th.FrameUse < 0 then
    Th.FrameUse := 0;
  Dec(Th.Tics);
  if Th.Tics > 0 then
    Exit;
  if Th.FrameUse = 0 then
    Th.FrameUse := 1
  else
    Th.FrameUse := 0;
  Th.Tics := Dur;
end;

function StepOf(Th: TMapThing; Dir: Integer; out NX, NY: Integer): Boolean;
var
  TrueX, TrueY: Int64;
begin
  Result := (Dir >= 0) and (Dir < 8) and (Th <> nil);
  if not Result then
    Exit;
  // speed * 47000 nao cabe num passo inteiro. O resto fica no ator, senão o
  // segundo passo cai uma unidade antes e esbarra na quina que o Node passa.
  TrueX := Int64(Th.X) * 65536 + Th.XFrac + Int64(Th.Speed) * XS[Dir];
  TrueY := Int64(Th.Y) * 65536 + Th.YFrac + Int64(Th.Speed) * YS[Dir];
  NX := Integer(TrueX div 65536);
  NY := Integer(TrueY div 65536);
  Th.StepDir := Dir;
  Th.StepFX := Integer(TrueX - Int64(NX) * 65536);
  Th.StepFY := Integer(TrueY - Int64(NY) * 65536);
end;

procedure TEnemies.NewDir(Th: TMapThing);
var
  Old, Turn, D2, D3, Nx, Ny, TDir, Start: Integer;
  Dx, Dy: Int64;
begin
  if (Th.Target <> nil) and (not Th.Target.Dead) and (Th.Target.Health > 0) then
  begin
    Dx := Int64(Th.Target.X) * 65536 + Th.Target.XFrac;
    Dy := Int64(Th.Target.Y) * 65536 + Th.Target.YFrac;
  end
  else if FPlayer <> nil then
  begin
    Dx := FPlayer.X;
    Dy := FPlayer.Y;
  end
  else
    Exit;
  Dx := Dx - (Int64(Th.X) * 65536 + Th.XFrac);
  Dy := Dy - (Int64(Th.Y) * 65536 + Th.YFrac);
  Old := Th.MoveDir;
  if (Old >= 0) and (Old < 8) then
    Turn := OPP[Old]
  else
    Turn := NODIR;
  if Dx > 10 * 65536 then
    D2 := 0
  else if Dx < -10 * 65536 then
    D2 := 4
  else
    D2 := NODIR;
  if Dy < -10 * 65536 then
    D3 := 6
  else if Dy > 10 * 65536 then
    D3 := 2
  else
    D3 := NODIR;
  if (D2 <> NODIR) and (D3 <> NODIR) then
  begin
    if Dy < 0 then
    begin
      if Dx > 0 then
        Th.MoveDir := 7
      else
        Th.MoveDir := 5;
    end
    else if Dx > 0 then
      Th.MoveDir := 1
    else
      Th.MoveDir := 3;
    if (Th.MoveDir <> Turn) and StepOf(Th, Th.MoveDir, Nx, Ny) and TryStep(Th, Nx, Ny) then
    begin
      Th.MoveCount := Rnd and 15;
      Exit;
    end;
  end;
  if (Rnd > 200) or (Abs(Dy) > Abs(Dx)) then
  begin
    TDir := D2;
    D2 := D3;
    D3 := TDir;
  end;
  if D2 = Turn then
    D2 := NODIR;
  if D3 = Turn then
    D3 := NODIR;
  if (D2 <> NODIR) and StepOf(Th, D2, Nx, Ny) then
  begin
    Th.MoveDir := D2;
    if TryStep(Th, Nx, Ny) then
    begin
      Th.MoveCount := Rnd and 15;
      Exit;
    end;
  end;
  if (D3 <> NODIR) and StepOf(Th, D3, Nx, Ny) then
  begin
    Th.MoveDir := D3;
    if TryStep(Th, Nx, Ny) then
    begin
      Th.MoveCount := Rnd and 15;
      Exit;
    end;
  end;
  if (Old <> NODIR) and StepOf(Th, Old, Nx, Ny) then
  begin
    Th.MoveDir := Old;
    if TryStep(Th, Nx, Ny) then
    begin
      Th.MoveCount := Rnd and 15;
      Exit;
    end;
  end;
  Start := Rnd and 1;
  if Start <> 0 then
  begin
    for TDir := 0 to 7 do
      if (TDir <> Turn) and StepOf(Th, TDir, Nx, Ny) then
      begin
        Th.MoveDir := TDir;
        if TryStep(Th, Nx, Ny) then
        begin
          Th.MoveCount := Rnd and 15;
          Exit;
        end;
      end;
  end
  else
    for TDir := 7 downto 0 do
      if (TDir <> Turn) and StepOf(Th, TDir, Nx, Ny) then
      begin
        Th.MoveDir := TDir;
        if TryStep(Th, Nx, Ny) then
        begin
          Th.MoveCount := Rnd and 15;
          Exit;
        end;
      end;
  if (Turn <> NODIR) and StepOf(Th, Turn, Nx, Ny) then
  begin
    Th.MoveDir := Turn;
    if TryStep(Th, Nx, Ny) then
    begin
      Th.MoveCount := Rnd and 15;
      Exit;
    end;
  end;
  Th.MoveDir := NODIR;
end;

procedure TEnemies.Hitscan(Th: TMapThing; Pellets: Integer);
const
  MISSILERANGE = 32 * 64 * 65536;
var
  N, Dmg, H, FX, FY, FZ, K, AimX, AimY, StopZ: Integer;
  Faced, Ang: Cardinal;
  Body, Hit: TMapThing;
  Sub: TSubsector;
  StopLine: TLine;
  Blocked: Boolean;
begin
  if (Th = nil) or (FWorld = nil) or (FPlayer = nil) then
    Exit;
  // The player has no mobj, so a monster aimed at him keeps a nil target.
  // After he dies the corpse is not shootable: the shot still leaves, and a
  // pellet can hit whoever is standing behind the body.
  Body := nil;
  if FPlayer.Health > 0 then
  begin
    // O jogador nao esta na lista de coisas. Sem este corpo o tiro do monstro
    // nao tem em quem mirar e nao gasta o sangue nem a chance de dor.
    Body := TMapThing.Create;
    Body.Health := FPlayer.Health;
    Body.ActorFlags := 4;
    Body.Radius := 16 * 65536;
    Body.BodyHeight := 56 * 65536;
    Body.HasZ := True;
    Body.Z := FPlayer.Z;
    Body.ThingType := -1;
    Body.X := Integer(Int64(FPlayer.X) div 65536);
    Body.Y := Integer(Int64(FPlayer.Y) div 65536);
    Body.XFrac := Integer(Int64(FPlayer.X) - Int64(Body.X) * 65536);
    Body.YFrac := Integer(Int64(FPlayer.Y) - Int64(Body.Y) * 65536);
    FWorld.AddThing(Body);
  end;
  FX := AsI32(Int64(Th.X) * 65536 + Th.XFrac);
  FY := AsI32(Int64(Th.Y) * 65536 + Th.YFrac);
  FZ := 0;
  if Th.HasZ then
    FZ := Th.Z
  else
  begin
    Sub := FWorld.PointInSubsector(FX, FY);
    if (Sub <> nil) and (Sub.Sector <> nil) then
      FZ := Sub.Sector.FloorHeight;
  end;
  H := Th.BodyHeight;
  if H <= 0 then
    H := 56 * 65536;
  AimX := FPlayer.X;
  AimY := FPlayer.Y;
  if (Th.Target <> nil) and (not Th.Target.Dead) and (Th.Target.Health > 0) then
  begin
    AimX := AsI32(Int64(Th.Target.X) * 65536 + Th.Target.XFrac);
    AimY := AsI32(Int64(Th.Target.Y) * 65536 + Th.Target.YFrac);
  end;
  Faced := AngleTo(FX, FY, AimX, AimY);
  for N := 1 to Pellets do
  begin
    Ang := AsU32(Int64(Faced) + (Int64(Rnd - Rnd) shl 20));
    Dmg := (Rnd mod 5 + 1) * 3;
    Hit := GunTrace(FWorld, Th, FX, FY, FZ, H, Faced, Ang, MISSILERANGE, Blocked, StopLine, StopZ);
    if Hit <> nil then
    begin
      // P_SpawnBlood and P_SpawnPuff both draw four randoms. A barrel
      // (MF_NOBLOOD) still spawns a puff, so the draws happen either way,
      // and the pain roll stays the random after those four.
      for K := 1 to 4 do
        Rnd;
      if Hit = Body then
        FPlayer.Damage(Dmg, FX, FY, Th)
      else if LiveEnemies <> nil then
        FPlayer.Strike(Hit, Dmg, FX, FY, Th);
    end
    else if Blocked and not SkyPuffSkip(StopLine, StopZ) then
      for K := 1 to 4 do
        Rnd;
  end;
  if Body <> nil then
    FWorld.RemoveThing(Body);
end;

procedure TEnemies.SpawnBall(Th: TMapThing; const Sprite: string; Speed, Dmg, Spread: Integer; BamExtra: Integer);
var
  Ball: TMapThing;
  Sub: TSubsector;
  Px, Py, Far, Steps, Feet: Integer;
  Fx, Fy, Dx64, Dy64, Far64: Int64;
  Ang: Cardinal;
begin
  if (Th = nil) or (FWorld = nil) then
    Exit;
  Px := PlayerX;
  Py := PlayerY;
  if (Th.Target <> nil) and (not Th.Target.Dead) and (Th.Target.Health > 0) then
  begin
    Px := Th.Target.X;
    Py := Th.Target.Y;
    Ang := AngleTo(AsI32(Int64(Th.X) * 65536 + Th.XFrac), AsI32(Int64(Th.Y) * 65536 + Th.YFrac),
      AsI32(Int64(Th.Target.X) * 65536 + Th.Target.XFrac),
      AsI32(Int64(Th.Target.Y) * 65536 + Th.Target.YFrac));
  end
  else if FPlayer <> nil then
    Ang := AngleTo(AsI32(Int64(Th.X) * 65536 + Th.XFrac), AsI32(Int64(Th.Y) * 65536 + Th.YFrac),
      FPlayer.X, FPlayer.Y)
  else
    Ang := BamOf(Degrees(Th.X, Th.Y, Px, Py));
  if Spread <> 0 then
    Ang := AsU32(Int64(Ang) + Int64(Spread) * $40000000 div 90);
  Ball := TMapThing.Create;
  Ball.X := Th.X;
  Ball.Y := Th.Y;
  Ball.XFrac := Th.XFrac;
  Ball.YFrac := Th.YFrac;
  Ball.ThingType := 0;
  Ball.Options := 7;
  Ball.SprName := Sprite;
  Ball.SprFrame := 0;
  Ball.Ai := 4;
  Ball.Speed := Speed;
  Ball.MissileDmg := Dmg;
  Ball.Source := Th;
  Ball.Radius := 6 * 65536;
  Ball.BodyHeight := 8 * 65536;
  Ball.HasZ := True;
  Ball.FrameUse := 0;
  Sub := FWorld.PointInSubsector(AsI32(Int64(Th.X) * 65536), AsI32(Int64(Th.Y) * 65536));
  if (Sub <> nil) and (Sub.Sector <> nil) then
    Ball.Z := AsI32(Int64(Sub.Sector.FloorHeight) + 32 * 65536)
  else
    Ball.Z := 32 * 65536;
  Ball.MomX := FixedMul(Speed * 65536, FineCos(Ang));
  Ball.MomY := FixedMul(Speed * 65536, FineSin(Ang));
  Far := Dist(Th.X, Th.Y, Px, Py);
  Steps := 1;
  if Speed > 0 then
    Steps := Far div Speed;
  if Steps < 1 then
    Steps := 1;
  if (Th.Target <> nil) and (not Th.Target.Dead) and (Th.Target.Health > 0) then
  begin
    // P_SpawnMissile slopes to the chase target. A mancubus fighting a
    // lost soul is not aiming at the player's feet.
    Feet := ThingBaseZ(FWorld, Th);
    Dx64 := Abs((Int64(Th.Target.X) * 65536 + Th.Target.XFrac) -
      (Int64(Th.X) * 65536 + Th.XFrac));
    Dy64 := Abs((Int64(Th.Target.Y) * 65536 + Th.Target.YFrac) -
      (Int64(Th.Y) * 65536 + Th.YFrac));
    if Dx64 < Dy64 then
      Far64 := Dx64 + Dy64 - (Dx64 shr 1)
    else
      Far64 := Dx64 + Dy64 - (Dy64 shr 1);
    Steps := 1;
    if Speed > 0 then
      Steps := Integer(Far64 div (Int64(Speed) * 65536));
    if Steps < 1 then
      Steps := 1;
    Ball.MomZ := Integer((Int64(ThingBaseZ(FWorld, Th.Target)) - Feet) div Steps);
  end
  else if FPlayer <> nil then
    // P_SpawnMissile aims from the shooter's feet to the target's feet.
    // The ball itself is spawned 32 units higher, and that offset is not
    // part of the slope.
    Ball.MomZ := (FPlayer.Z - (Ball.Z - 32 * 65536)) div Steps;
  Ball.LastLook := Rnd mod 4;
  Ball.Tics := 1;
  Ball.Tics := Ball.Tics - (Rnd and 3);
  if Ball.Tics < 1 then
    Ball.Tics := 1;
  Fx := Int64(Ball.X) * 65536 + Ball.XFrac + Ball.MomX div 2;
  Fy := Int64(Ball.Y) * 65536 + Ball.YFrac + Ball.MomY div 2;
  Ball.X := Integer(Fx div 65536);
  Ball.Y := Integer(Fy div 65536);
  Ball.XFrac := Integer(Fx - Int64(Ball.X) * 65536);
  Ball.YFrac := Integer(Fy - Int64(Ball.Y) * 65536);
  Ball.Z := AsI32(Int64(Ball.Z) + Ball.MomZ div 2);
  // FatAttack yaws the shot after P_CheckMissileSpawn. The nudge stays on
  // the aim line; only the flying mom changes.
  if BamExtra <> 0 then
  begin
    Ang := AsU32(Int64(Ang) + BamExtra);
    Ball.MomX := FixedMul(Speed * 65536, FineCos(Ang));
    Ball.MomY := FixedMul(Speed * 65536, FineSin(Ang));
  end;
  FWorld.AddThing(Ball);
end;

procedure TEnemies.Attack(Th: TMapThing);
var
  Px, Py: Integer;
begin
  if (FPlayer = nil) or (FPlayer.Health <= 0) then
  begin
    Th.Ai := 1;
    Th.FrameUse := 0;
    Th.Tics := 0;
    Exit;
  end;
  Px := PlayerX;
  Py := PlayerY;
  Th.Angle := Degrees(Th.X, Th.Y, Px, Py);
  Dec(Th.Tics);
  if (not Th.DidFire) and (Th.Tics <= 10) then
  begin
    Th.DidFire := True;
    Th.FrameUse := 5;
    case Th.Kind of
      1, 9:
        begin
          Hear(Th, 'shotgn');
          Hitscan(Th, 3);
        end;
      3:
        if InMelee(Th) then
        begin
          Hear(Th, 'claw');
          FPlayer.Damage((Rnd mod 8 + 1) * 3, AsI32(Int64(Th.X) * 65536 + Th.XFrac), AsI32(Int64(Th.Y) * 65536 + Th.YFrac), Th);
        end
        else
        begin
          Hear(Th, 'firsht');
          SpawnBall(Th, 'BAL1', 10, 3, 0);
        end;
      4:
        if InMelee(Th) then
        begin
          Hear(Th, 'claw');
          FPlayer.Damage((Rnd mod 8 + 1) * 3, AsI32(Int64(Th.X) * 65536 + Th.XFrac), AsI32(Int64(Th.Y) * 65536 + Th.YFrac), Th);
        end;
      5, 6:
        if InMelee(Th) then
        begin
          Hear(Th, 'claw');
          FPlayer.Damage((Rnd mod 8 + 1) * 3, AsI32(Int64(Th.X) * 65536 + Th.XFrac), AsI32(Int64(Th.Y) * 65536 + Th.YFrac), Th);
        end
        else if Th.Kind = 6 then
        begin
          Hear(Th, 'firsht');
          SpawnBall(Th, 'BAL2', 10, 5, 0);
        end
        else
        begin
          Hear(Th, 'firsht');
          SpawnBall(Th, 'BAL2', 15, 8, 0);
        end;
      8:
        begin
          Hear(Th, 'rlaunc');
          SpawnBall(Th, 'MISL', 20, 20, 0);
        end;
      10:
        begin
          Hear(Th, 'firsht');
          SpawnBall(Th, 'MANF', 20, 8, -20);
          SpawnBall(Th, 'MANF', 20, 8, 0);
          SpawnBall(Th, 'MANF', 20, 8, 20);
        end;
    else
      begin
        Hear(Th, 'pistol');
        Hitscan(Th, 1);
      end;
    end;
  end;
  if Th.Tics <= 0 then
  begin
    Th.Ai := 2;
    Th.DidFire := False;
    Th.MoveCount := 15 + (Rnd and 15);
    Th.FrameUse := 0;
  end;
end;

procedure TEnemies.FaceSkull(Th: TMapThing);
begin
  // S_SKULL_ATK1 is A_FaceTarget for 10 tics. The charge starts the tic that
  // state ends, and the first step is the tic after that.
  Th.JustAttacked := True;
  Th.Ai := 8;
  Th.Tics := 10;
end;

procedure TEnemies.LaunchSkull(Th: TMapThing);
var
  Sx, Sy, Ax, Ay, Z, Tz, Steps: Integer;
  Dx, Dy, Dist, Rise: Int64;
  Ang: Cardinal;
begin
  // A_SkullAttack sets the momentum once. The soul keeps that line until a
  // wall stops it; it does not home in on the player every tic.
  Th.JustAttacked := True;
  Th.Ai := 5;
  Sx := AsI32(Int64(Th.X) * 65536 + Th.XFrac);
  Sy := AsI32(Int64(Th.Y) * 65536 + Th.YFrac);
  if (Th.Target <> nil) and (not Th.Target.Dead) and (Th.Target.Health > 0) then
  begin
    Ax := AsI32(Int64(Th.Target.X) * 65536 + Th.Target.XFrac);
    Ay := AsI32(Int64(Th.Target.Y) * 65536 + Th.Target.YFrac);
    Tz := ThingBaseZ(FWorld, Th.Target);
    if Th.Target.BodyHeight > 0 then
      Tz := Tz + Th.Target.BodyHeight div 2
    else
      Tz := Tz + 28 * 65536;
  end
  else if FPlayer <> nil then
  begin
    Ax := FPlayer.X;
    Ay := FPlayer.Y;
    Tz := FPlayer.Z + 28 * 65536;
  end
  else
    Exit;
  Ang := AngleTo(Sx, Sy, Ax, Ay);
  Th.MomX := FixedMul(20 * 65536, FineCos(Ang));
  Th.MomY := FixedMul(20 * 65536, FineSin(Ang));
  Dx := Abs(Int64(Ax) - Sx);
  Dy := Abs(Int64(Ay) - Sy);
  if Dx < Dy then
    Dist := Dx + Dy - (Dx div 2)
  else
    Dist := Dx + Dy - (Dy div 2);
  Steps := Integer(Dist div (20 * 65536));
  if Steps < 1 then
    Steps := 1;
  if Th.HasZ then
    Z := Th.Z
  else
  begin
    Z := ThingBaseZ(FWorld, Th);
    Th.HasZ := True;
    Th.Z := Z;
  end;
  Rise := Int64(Tz) - Z;
  if Rise >= 0 then
    Th.MomZ := Integer(Rise div Steps)
  else
    Th.MomZ := -Integer(((-Rise) + Steps - 1) div Steps);
end;

procedure TEnemies.FlySkull(Th: TMapThing);
var
  Ox, Oy, Fx, Fy, Nx, Ny, FloorZ, CeilZ, H, I, Dmg: Integer;
  XMove, YMove, StepX, StepY: Integer;
  Landed, HitNow: Boolean;
  Hit: TLine;
  Sub: TSubsector;
  Other, Saved: TMapThing;

  procedure Land;
  begin
    Th.MomX := 0;
    Th.MomY := 0;
    Th.MomZ := 0;
    // The charge ends in the spawn state. A_Look clears the threshold and
    // picks up whoever last made a noise, which is the player here.
    Th.Threshold := 0;
    Th.Target := nil;
    Th.Ai := 2;
    Chase(Th);
    if Th.Ai = 2 then
      Th.Tics := RunPeriod(Th.ThingType) - 1;
  end;

  procedure Rise;
  begin
    if not Th.HasZ then
    begin
      Th.HasZ := True;
      Th.Z := ThingBaseZ(FWorld, Th);
    end;
    Th.Z := AsI32(Int64(Th.Z) + Th.MomZ);
    FloorZ := 0;
    CeilZ := 0;
    Sub := FWorld.PointInSubsector(AsI32(Int64(Th.X) * 65536 + Th.XFrac), AsI32(Int64(Th.Y) * 65536 + Th.YFrac));
    if (Sub <> nil) and (Sub.Sector <> nil) then
    begin
      FloorZ := Sub.Sector.FloorHeight;
      CeilZ := Sub.Sector.CeilingHeight;
    end;
    H := Th.BodyHeight;
    if H <= 0 then
      H := 56 * 65536;
    if Th.Z <= FloorZ then
    begin
      if Th.MomZ < 0 then
        Th.MomZ := 0;
      Th.Z := FloorZ;
      Th.MomZ := -Th.MomZ;
    end
    else if Int64(Th.Z) + H > CeilZ then
    begin
      if Th.MomZ > 0 then
        Th.MomZ := 0;
      Th.Z := CeilZ - H;
      Th.MomZ := -Th.MomZ;
    end;
  end;

begin
  // A blocked charge keeps SKULLFLY for one more tic with no momentum.
  // That next tic is the one that goes back to the chase and picks a new dir.
  if (Th.MomX = 0) and (Th.MomY = 0) then
  begin
    Land;
    Exit;
  end;
  XMove := Th.MomX;
  YMove := Th.MomY;
  if XMove > 30 * 65536 then
    XMove := 30 * 65536
  else if XMove < -30 * 65536 then
    XMove := -30 * 65536;
  if YMove > 30 * 65536 then
    YMove := 30 * 65536
  else if YMove < -30 * 65536 then
    YMove := -30 * 65536;
  Landed := False;
  Ox := AsI32(Int64(Th.X) * 65536 + Th.XFrac);
  Oy := AsI32(Int64(Th.Y) * 65536 + Th.YFrac);
  while (XMove <> 0) or (YMove <> 0) do
  begin
    if (XMove > 15 * 65536) or (YMove > 15 * 65536) then
    begin
      StepX := XMove div 2;
      StepY := YMove div 2;
      XMove := StepX;
      YMove := StepY;
    end
    else
    begin
      StepX := XMove;
      StepY := YMove;
      XMove := 0;
      YMove := 0;
    end;
    Fx := AsI32(Int64(Ox) + StepX);
    Fy := AsI32(Int64(Oy) + StepY);
    HitNow := False;
    if not Landed and (FPlayer <> nil) and (FPlayer.Health > 0) and
      (Abs(Int64(Fx) - FPlayer.X) < Int64(Th.Radius) + 16 * 65536) and
      (Abs(Int64(Fy) - FPlayer.Y) < Int64(Th.Radius) + 16 * 65536) then
    begin
      FPlayer.Damage((Rnd mod 8 + 1) * 3, Ox, Oy, Th);
      Land;
      Landed := True;
      HitNow := True;
    end;
    if not Landed then
      for I := 0 to FWorld.ThingCount - 1 do
      begin
        Other := FWorld.ThingAt(I);
        if (Other = nil) or (Other = Th) or (Other.FrameUse = -2) or ((Other.ActorFlags and 7) = 0) then
          Continue;
        if not InThingBlocks(Fx, Fy, Th.Radius,
          AsI32(Int64(Other.X) * 65536 + Other.XFrac),
          AsI32(Int64(Other.Y) * 65536 + Other.YFrac)) then
          Continue;
        if (Abs(Int64(Fx) - (Int64(Other.X) * 65536 + Other.XFrac)) < Int64(Th.Radius) + Other.Radius) and
          (Abs(Int64(Fy) - (Int64(Other.Y) * 65536 + Other.YFrac)) < Int64(Th.Radius) + Other.Radius) then
        begin
          Dmg := (Rnd mod 8 + 1) * 3;
          if Other.Health > 0 then
          begin
            // P_DamageMobj credits the charging skull, not whoever it chased.
            Saved := Th.Source;
            Th.Source := Th;
            Blast(Other, Th, Dmg);
            Th.Source := Saved;
          end;
          Land;
          Landed := True;
          HitNow := True;
          Break;
        end;
      end;
    if HitNow then
    begin
      Ox := AsI32(Int64(Th.X) * 65536 + Th.XFrac);
      Oy := AsI32(Int64(Th.Y) * 65536 + Th.YFrac);
      Continue;
    end;
    Nx := Integer(Int64(Fx) div 65536);
    Ny := Integer(Int64(Fy) div 65536);
    Th.StepFX := Integer(Int64(Fx) - Int64(Nx) * 65536);
    Th.StepFY := Integer(Int64(Fy) - Int64(Ny) * 65536);
    Th.StepDir := 0;
    if Blocked(Th, Nx, Ny, Hit) then
    begin
      Th.StepDir := -1;
      Th.MomX := 0;
      Th.MomY := 0;
      Continue;
    end;
    Th.StepDir := -1;
    Th.X := Nx;
    Th.Y := Ny;
    Th.XFrac := Th.StepFX;
    Th.YFrac := Th.StepFY;
    Ox := Fx;
    Oy := Fy;
  end;
  if not Landed then
    Rise;
end;

procedure TEnemies.Chase(Th: TMapThing);
var
  Chance, Nx, Ny, Ox, Oy: Integer;
  Ax, Ay, Dx, Dy, Span: Int64;
  Aim: TMapThing;
  CanShoot: Boolean;
begin
  if Th.Reaction > 0 then
    Dec(Th.Reaction);
  // A_Chase drops the threshold before it gives up on a dead target.
  // The next hit can then switch the monster onto whoever shot it.
  if Th.Threshold > 0 then
  begin
    if (Th.Target <> nil) and (Th.Target.Dead or (Th.Target.Health <= 0)) then
      Th.Threshold := 0
    else
      Dec(Th.Threshold);
  end;
  if (FPlayer = nil) or (FPlayer.Health <= 0) then
  begin
    // The player corpse is not a target. A monster aimed at another
    // monster keeps chasing it.
    if (Th.Target = nil) or Th.Target.Dead or (Th.Target.Health <= 0) then
    begin
      Th.Ai := 1;
      Th.FrameUse := 0;
      Th.State := SpawnStateOf(Th.ThingType);
      Th.Tics := StandPeriod(Th.ThingType);
      Exit;
    end;
  end;
  // A dead target sends the monster back through A_Look on this same tic.
  // The see-sound roll happens before the chase that picks a new direction.
  if (Th.Target <> nil) and (Th.Target.Dead or (Th.Target.Health <= 0)) then
  begin
    Th.Target := nil;
    if not LookSight(Th) then
    begin
      Th.Ai := 1;
      Wake(Th);
    end;
    Exit;
  end;
  if Th.JustAttacked then
  begin
    Th.JustAttacked := False;
    NewDir(Th);
    Exit;
  end;
  if ((Th.Kind = 3) or (Th.Kind = 4) or (Th.Kind = 5) or (Th.Kind = 6)) and
    InMelee(Th) and Sees(Th) then
  begin
    EnterAttack(Th);
    Exit;
  end;
  if TargetMelee(Th) then
  begin
    EnterAttack(Th);
    Exit;
  end;
  // P_CheckMissileRange aims at the monster's target. The shot on DEMO1
  // tic 2478 is at another trooper, and the player is out of sight.
  Aim := nil;
  if (Th.Target <> nil) and (not Th.Target.Dead) and (Th.Target.Health > 0) then
    Aim := Th.Target;
  CanShoot := False;
  if (Th.Kind <> 4) and (Th.MoveCount = 0) then
  begin
    if Aim <> nil then
      CanShoot := SeesThing(Th, Aim)
    else
      CanShoot := LookSight(Th);
  end;
  if CanShoot then
  begin
    // Vanilla MF_JUSTHIT: a pain that landed earlier forces the next shot
    // with no distance roll, as soon as movecount reaches 0.
    if Th.JustHit then
    begin
      Th.JustHit := False;
      Th.JustAttacked := True;
      if Th.Kind = 7 then
        FaceSkull(Th)
      else
        EnterAttack(Th);
      Exit;
    end;
    if Th.Reaction = 0 then
    begin
      // P_CheckMissileRange subtracts 64*FRACUNIT from the fixed-point
      // distance before shifting. Map units round the other way and the
      // roll on DEMO1 tic 4343 sits on that one-unit gap.
      if Aim <> nil then
      begin
        Ax := Int64(Aim.X) * 65536 + Aim.XFrac;
        Ay := Int64(Aim.Y) * 65536 + Aim.YFrac;
      end
      else
      begin
        Ax := FPlayer.X;
        Ay := FPlayer.Y;
      end;
      Dx := Abs(Ax - (Int64(Th.X) * 65536 + Th.XFrac));
      Dy := Abs(Ay - (Int64(Th.Y) * 65536 + Th.YFrac));
      if Dx < Dy then
        Span := Dx + Dy - (Dx shr 1)
      else
        Span := Dx + Dy - (Dy shr 1);
      Span := Span - Int64(64) * 65536;
      if (Th.Kind <> 3) and (Th.Kind <> 5) and (Th.Kind <> 6) then
        Span := Span - Int64(128) * 65536;
      if Span < 0 then
        Chance := 0
      else
        Chance := Integer(Span shr 16);
      // Lost soul: vanilla halves the distance before the 200 cap.
      if Th.Kind = 7 then
        Chance := Chance shr 1;
      if Chance > 200 then
        Chance := 200;
      if Rnd >= Chance then
      begin
        Th.JustAttacked := True;
        if Th.Kind = 7 then
          FaceSkull(Th)
        else
          EnterAttack(Th);
        Exit;
      end;
    end;
  end;
  Ox := Th.X;
  Oy := Th.Y;
  Dec(Th.MoveCount);
  if (Th.MoveCount < 0) or not StepOf(Th, Th.MoveDir, Nx, Ny) or not TryStep(Th, Nx, Ny) then
    NewDir(Th);
  if (Th.MoveDir >= 0) and (Th.MoveDir < 8) then
    Th.Angle := FACE[Th.MoveDir];
  if (Th.X <> Ox) or (Th.Y <> Oy) then
    Th.FrameUse := (FTime div 4) and 3
  else
    Th.FrameUse := 0;
  if Rnd < 3 then
    case Th.ThingType of
      3004, 9, 65, 67, 84: Hear(Th, 'posact');
      64: Hear(Th, 'vilact');
      66: Hear(Th, 'skeact');
      3001: Hear(Th, 'bgact');
      68: Hear(Th, 'bspact');
    else
      Hear(Th, 'dmact');
    end;
end;

procedure TEnemies.AdvanceDeath(Th: TMapThing);
var
  Last, Dur: Integer;
begin
  if (Th = nil) or (Th.FrameUse < 0) then
  begin
    Th.Ai := 0;
    Exit;
  end;
  Dec(Th.Tics);
  if Th.Tics > 0 then
    Exit;
  case Th.ThingType of
    3004, 9, 84: Last := 11;
    3001: Last := 12;
    3002, 58: Last := 13;
    3003, 69: Last := 14;
  else
    begin
      Th.Ai := 0;
      Exit;
    end;
  end;
  if Th.FrameUse >= Last then
  begin
    Th.FrameUse := Last;
    Th.Ai := 0;
    Exit;
  end;
  Inc(Th.FrameUse);
  if Th.FrameUse >= Last then
  begin
    Th.FrameUse := Last;
    Th.Ai := 0;
    Exit;
  end;
  Dur := 5;
  case Th.ThingType of
    3001:
      if Th.FrameUse <= 9 then
        Dur := 8
      else
        Dur := 6;
    3002, 58:
      if Th.FrameUse <= 9 then
        Dur := 8
      else
        Dur := 4;
    3003, 69: Dur := 8;
  end;
  Th.Tics := Dur;
end;

procedure TEnemies.TickMissile(Th: TMapThing);
var
  Px, Py, OldX, OldY, OldZ, I, Rad, NX, NY, Best, Ax, Ay, Bx, By, Along, ZAt, BaseZ, Tall, Slack, FloorZ, CeilZ: Integer;
  Ox, Oy, OxF, OyF, PreX, PreY: Integer;
  Ex, Ey: Int64;
  Sub: TSubsector;
  Other, Victim: TMapThing;
  Ln: TLine;
  Boom, Struck: Boolean;

  function TouchAt(Fx, Fy: Integer): TMapThing;
  var
    J, Base, TallH: Integer;
    Who: TMapThing;
    Reach, Ox, Oy: Int64;
    Sec: TSubsector;
  begin
    Result := nil;
    for J := 0 to FWorld.ThingCount - 1 do
    begin
      Who := FWorld.ThingAt(J);
      if (Who = nil) or (Who = Th) or Who.Dead or (Who.Health <= 0) then
        Continue;
      if (Who.ActorFlags and 4) = 0 then
        Continue;
      if Th.Radius > 0 then
        Reach := Int64(Th.Radius) + Who.Radius
      else
        Reach := Int64(11 * 65536) + Who.Radius;
      Ox := Int64(Who.X) * 65536 + Who.XFrac;
      Oy := Int64(Who.Y) * 65536 + Who.YFrac;
      if (Abs(Ox - Fx) >= Reach) or (Abs(Oy - Fy) >= Reach) then
        Continue;
      Sec := FWorld.PointInSubsector(AsI32(Ox), AsI32(Oy));
      if (Sec = nil) or (Sec.Sector = nil) then
        Continue;
      if (Who.ActorFlags and 256) <> 0 then
        Base := AsI32(Int64(Sec.Sector.CeilingHeight) - Who.BodyHeight)
      else
        Base := Sec.Sector.FloorHeight;
      TallH := Who.BodyHeight;
      if TallH < 32 * 65536 then
        TallH := 56 * 65536;
      if (Th.Z + 8 * 65536 + 64 * 65536 < Base) or (Th.Z - 64 * 65536 > Base + TallH) then
        Continue;
      Exit(Who);
    end;
  end;

begin
  if (Th = nil) or (Th.FrameUse = -2) then
    Exit;
  if Th.Ai = 7 then
  begin
    Dec(Th.Tics);
    if Th.Tics > 0 then
      Exit;
    Inc(Th.SprFrame);
    Th.FrameUse := Th.SprFrame;
    if (((Th.SprName = 'PLSE') or (Th.SprName = 'BEXP')) and (Th.SprFrame > 4)) or
      ((Th.SprName <> 'PLSE') and (Th.SprName <> 'BEXP') and (Th.SprFrame > 3)) then
    begin
      Th.FrameUse := -2;
      Th.Ai := 0;
    end
    else
      Th.Tics := 5;
    Exit;
  end;
  if Th.Ai <> 4 then
    Exit;
  OldX := Th.X;
  OldY := Th.Y;
  // PIT_CheckThing uses the height from before this tic's Z step.
  OldZ := Th.Z;
  Boom := False;
  Struck := False;
  // P_XYMovement splits a step only when a positive axis exceeds MAXMOVE/2.
  // The barrel on DEMO1 sits in that first half, so the rocket stops before it.
  if Th.FromPlayer and ((Th.MomX > 15 * 65536) or (Th.MomY > 15 * 65536)) then
  begin
    Other := TouchAt(AsI32(Int64(Th.X) * 65536 + Th.XFrac + Th.MomX div 2),
      AsI32(Int64(Th.Y) * 65536 + Th.YFrac + Th.MomY div 2));
    if Other <> nil then
    begin
      if FPlayer <> nil then
        FPlayer.Strike(Other, Th.MissileDmg * (Rnd mod 8 + 1));
      Struck := True;
      Boom := True;
    end;
  end;
  // A mancubus shot moves 20 units. The full step lands past a thin wall, so
  // the destination box never touches it. Vanilla splits that step and the
  // first half still crosses the wall.
  if not Boom and (not Th.FromPlayer) and
    ((Th.MomX > 15 * 65536) or (Th.MomY > 15 * 65536)) then
  begin
    Rad := Th.Radius;
    if Rad <= 0 then
      Rad := 6 * 65536;
    Ex := Int64(Th.X) * 65536 + Th.XFrac + Th.MomX div 2;
    Ey := Int64(Th.Y) * 65536 + Th.YFrac + Th.MomY div 2;
    Bx := AsI32(Ex);
    By := AsI32(Ey);
    for I := 0 to FWorld.ThingCount - 1 do
    begin
      Other := FWorld.ThingAt(I);
      if (Other = nil) or (Other = Th) or (Other = Th.Source) then
        Continue;
      if Other.Dead or (Other.Health <= 0) or ((Other.ActorFlags and 4) = 0) then
        Continue;
      if Other.Radius <= 0 then
        Continue;
      Ax := AsI32(Int64(Other.X) * 65536 + Other.XFrac);
      Ay := AsI32(Int64(Other.Y) * 65536 + Other.YFrac);
      Along := Other.Radius + Rad;
      if (Abs(Int64(Bx) - Ax) >= Along) or (Abs(Int64(By) - Ay) >= Along) then
        Continue;
      if Other.HasZ then
        BaseZ := Other.Z
      else
      begin
        Sub := FWorld.PointInSubsector(Ax, Ay);
        if (Sub = nil) or (Sub.Sector = nil) then
          BaseZ := 0
        else
          BaseZ := Sub.Sector.FloorHeight;
      end;
      Tall := Other.BodyHeight;
      if Tall <= 0 then
        Tall := 56 * 65536;
      if (OldZ > BaseZ + Tall) or (OldZ + 8 * 65536 < BaseZ) then
        Continue;
      if (Th.Source <> nil) and (Other.ThingType = Th.Source.ThingType) and
        (Other.ThingType <> 0) then
      begin
        Boom := True;
        Break;
      end;
      Blast(Other, Th, Th.MissileDmg * (Rnd mod 8 + 1));
      Boom := True;
      Break;
    end;
    if not Boom then
    for I := 0 to FWorld.LineCount - 1 do
    begin
      Ln := FWorld.LineAt(I);
      if Ln.BackSector <> nil then
        Continue;
      if not BoxStraddles(Bx, By, Rad, Ln) then
        Continue;
      Boom := True;
      Break;
    end;
  end;
  if not Boom then
  begin
  Slack := 64 * 65536;
  Ex := Int64(Th.X) * 65536 + Th.XFrac + Th.MomX;
  Ey := Int64(Th.Y) * 65536 + Th.YFrac + Th.MomY;
  NX := Integer(Ex div 65536);
  NY := Integer(Ey div 65536);
  Bx := AsI32(Ex);
  By := AsI32(Ey);
  begin
    Rad := Th.Radius;
    if Rad <= 0 then
      Rad := 11 * 65536;
    for I := 0 to FWorld.LineCount - 1 do
    begin
      Ln := FWorld.LineAt(I);
      if not BoxStraddles(Bx, By, Rad, Ln) then
        Continue;
      if MissileBlocked(Ln, Th.Z) then
      begin
        Boom := True;
        Break;
      end;
    end;
    if not Boom then
    begin
      Th.X := Integer(Ex div 65536);
      Th.Y := Integer(Ey div 65536);
      Th.XFrac := Integer(Ex - Int64(Th.X) * 65536);
      Th.YFrac := Integer(Ey - Int64(Th.Y) * 65536);
      Th.Z := AsI32(Int64(Th.Z) + Th.MomZ);
    end;
  end;
  if Th.FromPlayer then
  begin
    if not Boom then
    for I := 0 to FWorld.ThingCount - 1 do
    begin
      Other := FWorld.ThingAt(I);
      if (Other = nil) or (Other = Th) or Other.Dead or (Other.Health <= 0) then
        Continue;
      if (Other.ActorFlags and 4) = 0 then
        Continue;
      Ox := AsI32(Int64(Other.X) * 65536 + Other.XFrac);
      Oy := AsI32(Int64(Other.Y) * 65536 + Other.YFrac);
      Ex := Int64(Th.Radius);
      if Ex <= 0 then
        Ex := 11 * 65536;
      Ex := Ex + Other.Radius;
      if (Abs(Int64(Th.X) * 65536 + Th.XFrac - Ox) >= Ex) or
        (Abs(Int64(Th.Y) * 65536 + Th.YFrac - Oy) >= Ex) then
        Continue;
      Sub := FWorld.PointInSubsector(AsI32(Int64(Other.X) * 65536), AsI32(Int64(Other.Y) * 65536));
      if (Sub = nil) or (Sub.Sector = nil) then
        Continue;
      if (Other.ActorFlags and 256) <> 0 then
        BaseZ := AsI32(Int64(Sub.Sector.CeilingHeight) - Other.BodyHeight)
      else
        BaseZ := Sub.Sector.FloorHeight;
      Tall := Other.BodyHeight;
      if Tall < 32 * 65536 then
        Tall := 56 * 65536;
      if (Th.Z + 8 * 65536 + Slack < BaseZ) or (Th.Z - Slack > BaseZ + Tall) then
        Continue;
      // try_move failed, so the blast stays on the last open spot, one step back.
      Ex := Int64(Th.X) * 65536 + Th.XFrac - Th.MomX;
      Ey := Int64(Th.Y) * 65536 + Th.YFrac - Th.MomY;
      Th.X := Integer(Ex div 65536);
      Th.Y := Integer(Ey div 65536);
      Th.XFrac := Integer(Ex - Int64(Th.X) * 65536);
      Th.YFrac := Integer(Ey - Int64(Th.Y) * 65536);
      Th.Z := AsI32(Int64(Th.Z) - Th.MomZ);
      if FPlayer <> nil then
        FPlayer.Strike(Other, Th.MissileDmg * (Rnd mod 8 + 1));
      Struck := True;
      Boom := True;
      Break;
    end;
  end
  else
  begin
    Px := PlayerX;
    Py := PlayerY;
    Tall := Th.BodyHeight;
    if Tall <= 0 then
      Tall := 8 * 65536;
    if (FPlayer <> nil) and (FPlayer.Health > 0) and
      (Abs(Int64(Th.X) * 65536 + Th.XFrac - FPlayer.X) < 22 * 65536) and
      (Abs(Int64(Th.Y) * 65536 + Th.YFrac - FPlayer.Y) < 22 * 65536) and
      (Th.Z + Tall > FPlayer.Z) and (Th.Z < FPlayer.Z + 56 * 65536) then
    begin
      FPlayer.Damage(Th.MissileDmg * (Rnd mod 8 + 1),
        AsI32(Int64(Th.X) * 65536 + Th.XFrac - Th.MomX),
        AsI32(Int64(Th.Y) * 65536 + Th.YFrac - Th.MomY), Th.Source);
      Boom := True;
    end;
    if not Boom then
    begin
      Bx := AsI32(Int64(Th.X) * 65536 + Th.XFrac);
      By := AsI32(Int64(Th.Y) * 65536 + Th.YFrac);
      Rad := Th.Radius;
      if Rad <= 0 then
        Rad := 6 * 65536;
      for I := 0 to FWorld.ThingCount - 1 do
      begin
        Other := FWorld.ThingAt(I);
        if (Other = nil) or (Other = Th) or (Other = Th.Source) then
          Continue;
        if Other.Dead or (Other.Health <= 0) or ((Other.ActorFlags and 4) = 0) then
          Continue;
        if Other.Radius <= 0 then
          Continue;
        Ax := AsI32(Int64(Other.X) * 65536 + Other.XFrac);
        Ay := AsI32(Int64(Other.Y) * 65536 + Other.YFrac);
        Along := Other.Radius + Rad;
        if (Abs(Int64(Bx) - Ax) >= Along) or (Abs(Int64(By) - Ay) >= Along) then
          Continue;
        if Other.HasZ then
          BaseZ := Other.Z
        else
        begin
          Sub := FWorld.PointInSubsector(Ax, Ay);
          if (Sub = nil) or (Sub.Sector = nil) then
            BaseZ := 0
          else
            BaseZ := Sub.Sector.FloorHeight;
        end;
        Tall := Other.BodyHeight;
        if Tall <= 0 then
          Tall := 56 * 65536;
        if (OldZ > BaseZ + Tall) or (OldZ + 8 * 65536 < BaseZ) then
          Continue;
        if (Th.Source <> nil) and (Other.ThingType = Th.Source.ThingType) and
          (Other.ThingType <> 0) then
        begin
          Boom := True;
          Break;
        end;
        Ox := Th.X;
        Oy := Th.Y;
        OxF := Th.XFrac;
        OyF := Th.YFrac;
        PreX := AsI32(Int64(Th.X) * 65536 + Th.XFrac - Th.MomX);
        PreY := AsI32(Int64(Th.Y) * 65536 + Th.YFrac - Th.MomY);
        Th.X := Integer(PreX div 65536);
        Th.Y := Integer(PreY div 65536);
        Th.XFrac := Integer(PreX - Int64(Th.X) * 65536);
        Th.YFrac := Integer(PreY - Int64(Th.Y) * 65536);
        Th.Z := OldZ;
        Blast(Other, Th, Th.MissileDmg * (Rnd mod 8 + 1));
        Th.X := Ox;
        Th.Y := Oy;
        Th.XFrac := OxF;
        Th.YFrac := OyF;
        Boom := True;
        Break;
      end;
    end;
  end;
  end;
  if not Boom then
  begin
    Sub := FWorld.PointInSubsector(AsI32(Int64(Th.X) * 65536 + Th.XFrac),
      AsI32(Int64(Th.Y) * 65536 + Th.YFrac));
    FloorZ := 0;
    CeilZ := 0;
    if (Sub <> nil) and (Sub.Sector <> nil) then
    begin
      // P_CheckPosition raises the floor to the highest line the missile
      // box actually crosses. The centre sector can still be the pit below.
      FloorZ := Sub.Sector.FloorHeight;
      CeilZ := Sub.Sector.CeilingHeight;
      Rad := Th.Radius;
      if Rad <= 0 then
        Rad := 6 * 65536;
      Bx := AsI32(Int64(Th.X) * 65536 + Th.XFrac);
      By := AsI32(Int64(Th.Y) * 65536 + Th.YFrac);
      for I := 0 to FWorld.LineCount - 1 do
      begin
        Ln := FWorld.LineAt(I);
        if (Ln.BackSector = nil) or (Ln.FrontSector = nil) then
          Continue;
        if not BoxStraddles(Bx, By, Rad, Ln) then
          Continue;
        if Ln.FrontSector.FloorHeight > FloorZ then
          FloorZ := Ln.FrontSector.FloorHeight;
        if Ln.BackSector.FloorHeight > FloorZ then
          FloorZ := Ln.BackSector.FloorHeight;
      end;
    end;
    if (Sub = nil) or (Sub.Sector = nil) or (Th.Z <= FloorZ) or
      (Int64(Th.Z) + Th.BodyHeight > CeilZ) or not Sight(OldX, OldY, Th.X, Th.Y) then
      Boom := True;
  end;
  if Boom then
  begin
    // Fireballs jitter before the damage roll. A rocket's A_Explode runs
    // first, and the jitter is the last random of the blast.
    if Th.SprName <> 'MISL' then
      Rnd;
    Th.MomX := 0;
    Th.MomY := 0;
    Th.MomZ := 0;
    if Th.SprName = 'MISL' then
    begin
      // This blast reaches the player before the other monsters, which is
      // the order of the blockmap walk on DEMO1's first rocket.
      if FPlayer <> nil then
      begin
        Px := Abs(SHar32(FPlayer.X, 16) - Th.X);
        Py := Abs(SHar32(FPlayer.Y, 16) - Th.Y);
        if Px > Py then
          Rad := Px
        else
          Rad := Py;
        Rad := Rad - 16;
        if Rad < 0 then
          Rad := 0;
        if (Rad < 128) and ((Rad <= 64) or Sight(SHar32(FPlayer.X, 16), SHar32(FPlayer.Y, 16), Th.X, Th.Y)) then
        begin
          FPlayer.Damage(128 - Rad, AsI32(Int64(Th.X) * 65536 + Th.XFrac),
            AsI32(Int64(Th.Y) * 65536 + Th.YFrac), Th.Source);
        end;
      end;
      for I := 0 to FWorld.ThingCount - 1 do
      begin
        Other := FWorld.ThingAt(I);
        if (Other = nil) or (Other = Th) or Other.Dead or (Other.Health <= 0) then
          Continue;
        if (Other.ActorFlags and 4) = 0 then
          Continue;
        if (Other.ThingType = 7) or (Other.ThingType = 16) then
          Continue;
        Px := Abs(AsI32(Int64(Other.X) * 65536 + Other.XFrac - (Int64(Th.X) * 65536 + Th.XFrac)));
        Py := Abs(AsI32(Int64(Other.Y) * 65536 + Other.YFrac - (Int64(Th.Y) * 65536 + Th.YFrac)));
        if Px > Py then
          Rad := Px
        else
          Rad := Py;
        Rad := Rad - Other.Radius;
        if Rad < 0 then
          Rad := 0;
        Rad := Rad shr 16;
        if (Rad < 128) and Sight(Other.X, Other.Y, Th.X, Th.Y) and (FPlayer <> nil) then
          FPlayer.Strike(Other, 128 - Rad, AsI32(Int64(Th.X) * 65536 + Th.XFrac),
            AsI32(Int64(Th.Y) * 65536 + Th.YFrac), nil, True);
      end;
    end;
    if (Th.SprName = 'PLSS') and (not Struck) and (FPlayer <> nil) then
    begin
      Victim := nil;
      Best := 2147483647;
      for I := 0 to FWorld.ThingCount - 1 do
      begin
        Other := FWorld.ThingAt(I);
        if (Other = nil) or (Other = Th) or Other.Dead or (Other.Health <= 0) then
          Continue;
        if (Other.ActorFlags and 4) = 0 then
          Continue;
        Rad := Other.Radius shr 16;
        if Rad < 8 then
          Rad := 16;
        if ((Abs(Th.X - Other.X) >= Rad + 13) or (Abs(Th.Y - Other.Y) >= Rad + 13)) and
          ((Abs(OldX - Other.X) >= Rad + 13) or (Abs(OldY - Other.Y) >= Rad + 13)) then
          Continue;
        Sub := FWorld.PointInSubsector(AsI32(Int64(Other.X) * 65536), AsI32(Int64(Other.Y) * 65536));
        if (Sub = nil) or (Sub.Sector = nil) then
          Continue;
        if (Other.ActorFlags and 256) <> 0 then
          BaseZ := AsI32(Int64(Sub.Sector.CeilingHeight) - Other.BodyHeight)
        else
          BaseZ := Sub.Sector.FloorHeight;
        Tall := Other.BodyHeight;
        if Tall < 32 * 65536 then
          Tall := 56 * 65536;
        if (Th.Z + 8 * 65536 + Slack < BaseZ) or (Th.Z - Slack > BaseZ + Tall) then
          Continue;
        Along := Abs(Th.X - Other.X);
        if Abs(Th.Y - Other.Y) > Along then
          Along := Abs(Th.Y - Other.Y);
        if Along < Best then
        begin
          Best := Along;
          Victim := Other;
        end;
      end;
      if Victim <> nil then
        FPlayer.Strike(Victim, Th.MissileDmg * (Rnd mod 8 + 1));
    end;
    if (Th.SprName = 'MISL') or (Th.SprName = 'PLSS') then
    begin
      if Th.SprName = 'PLSS' then
      begin
        Th.SprName := 'PLSE';
        Th.SprFrame := 0;
      end
      else
        Th.SprFrame := 1;
      Th.FrameUse := Th.SprFrame;
      Th.Tics := 5;
      Th.Ai := 7;
      if Th.SprName = 'MISL' then
        Rnd;
      if Th.SprName = 'MISL' then
        PlaySfxAt('barexp', AsI32(Int64(Th.X) * 65536), AsI32(Int64(Th.Y) * 65536),
          AsI32(Int64(Th.X) * 65536), AsI32(Int64(Th.Y) * 65536));
    end
    else
    begin
      Th.FrameUse := -2;
      Th.Ai := 0;
    end;
  end;
end;

procedure TEnemies.Flood(Sec: TSector; Blocks: Integer);
var
  I: Integer;
  Ln: TLine;
  Other: TSector;
begin
  if (Sec = nil) or (Sec.Index < 0) or (Sec.Index >= Length(FVisit)) then
    Exit;
  if Sec.Index < Length(FHeard) then
    FHeard[Sec.Index] := True;
  if (FVisit[Sec.Index] = FGen) and (FBlocks[Sec.Index] <= Blocks + 1) then
    Exit;
  FVisit[Sec.Index] := FGen;
  FBlocks[Sec.Index] := Blocks + 1;
  for I := 0 to Sec.Lines.Count - 1 do
  begin
    Ln := Sec.Lines[I];
    if (Ln = nil) or ((Ln.Flags and 4) = 0) then
      Continue;
    if OpenHeight(Ln) <= 0 then
      Continue;
    if Ln.FrontSector = Sec then
      Other := Ln.BackSector
    else
      Other := Ln.FrontSector;
    if (Ln.Flags and 64) <> 0 then
    begin
      if Blocks = 0 then
        Flood(Other, 1);
    end
    else
      Flood(Other, Blocks);
  end;
end;

procedure TEnemies.Alert;
var
  Sub: TSubsector;
begin
  if (FWorld = nil) or (FPlayer = nil) then
    Exit;
  if Length(FVisit) <> FWorld.SectorCount then
  begin
    SetLength(FVisit, FWorld.SectorCount);
    SetLength(FBlocks, FWorld.SectorCount);
  end;
  if Length(FHeard) <> FWorld.SectorCount then
    SetLength(FHeard, FWorld.SectorCount);
  Inc(FGen);
  if FGen = 0 then
    Inc(FGen);
  Sub := FWorld.PointInSubsector(FPlayer.X, FPlayer.Y);
  if (Sub <> nil) and (Sub.Sector <> nil) then
    Flood(Sub.Sector, 0);
end;

procedure TEnemies.SetState(Th: TMapThing; State: Integer);
var
  Guard, Act: Integer;
begin
  if Th = nil then
    Exit;
  // S_NULL removes the mobj. A barrel's last frame has no A_Fall, so the
  // body stays solid unless it leaves the world here.
  if State <= 0 then
  begin
    Th.State := 0;
    Th.Tics := -1;
    Th.Health := 0;
    Th.Dead := True;
    Th.ActorFlags := Th.ActorFlags and not (2 or 4);
    Exit;
  end;
  Guard := 0;
  while (State > 0) and (Guard < 32) do
  begin
    Inc(Guard);
    if not StateOk(State) then
    begin
      Th.State := 0;
      Exit;
    end;
    Th.State := State;
    Th.Tics := StateTics(State);
    Th.SprFrame := StateFrame(State) and 32767;
    Th.FrameUse := Th.SprFrame;
    Act := StateAction(State);
    if Act <> 0 then
    begin
      RunAction(Th, Act);
      if Th.State <> State then
        Exit;
      Th.FrameUse := Th.SprFrame;
    end;
    if Th.Tics <> 0 then
      Exit;
    State := StateNext(State);
  end;
end;

function MassOf(Ed: Integer): Integer;
begin
  case Ed of
    3002, 58, 3005, 71: Result := 400;
    64, 66: Result := 500;
    68: Result := 600;
    3003, 69, 67, 16, 7: Result := 1000;
    3006: Result := 50;
    72, 88: Result := 10000000;
  else
    Result := 100;
  end;
end;

function TEnemies.SeesThing(From, ToTh: TMapThing): Boolean;
var
  SubA, SubB: TSubsector;
  Ax, Ay, Bx, By, Az, Ah, Bz, Bh, Eye: Integer;
  St: TSightTrace;
begin
  Result := False;
  if (From = nil) or (ToTh = nil) or (FWorld = nil) then
    Exit;
  Ax := AsI32(Int64(From.X) * 65536 + From.XFrac);
  Ay := AsI32(Int64(From.Y) * 65536 + From.YFrac);
  Bx := AsI32(Int64(ToTh.X) * 65536 + ToTh.XFrac);
  By := AsI32(Int64(ToTh.Y) * 65536 + ToTh.YFrac);
  SubA := FWorld.PointInSubsector(Ax, Ay);
  SubB := FWorld.PointInSubsector(Bx, By);
  if (SubA = nil) or (SubB = nil) or (SubA.Sector = nil) or (SubB.Sector = nil) then
    Exit;
  if FWorld.Rejects(SubA.Sector, SubB.Sector) then
    Exit;
  if From.HasZ then
    Az := From.Z
  else
    Az := SubA.Sector.FloorHeight;
  Ah := From.BodyHeight;
  if Ah <= 0 then
    Ah := 56 * 65536;
  if ToTh.HasZ then
    Bz := ToTh.Z
  else
    Bz := SubB.Sector.FloorHeight;
  Bh := ToTh.BodyHeight;
  if Bh <= 0 then
    Bh := 56 * 65536;
  Eye := AsI32(Int64(Az) + Ah - (Ah shr 2));
  St.X := Ax;
  St.Y := Ay;
  St.Dx := AsI32(Int64(Bx) - Ax);
  St.Dy := AsI32(Int64(By) - Ay);
  St.T2X := Bx;
  St.T2Y := By;
  St.Z := Eye;
  St.Top := AsI32(Int64(Bz) + Bh - Eye);
  St.Bottom := AsI32(Int64(Bz) - Eye);
  Inc(FSightGen);
  if FSightGen = 0 then
    Inc(FSightGen);
  if FWorld.NumNodes = 0 then
    Result := CrossSightSub(0, St)
  else
    Result := CrossSightBsp(FWorld.NumNodes - 1, St);
end;

procedure TEnemies.Blast(Victim, Spot: TMapThing; Amount: Integer);
var
  Sx, Sy, Vx, Vy, Push, Mass, Vz, Sz: Integer;
  Sub: TSubsector;
  Ang: Cardinal;
begin
  if (Victim = nil) or (Victim = Spot) or (Amount <= 0) or (Spot = nil) then
    Exit;
  if (Victim.Health <= 0) or ((Victim.ActorFlags and 4) = 0) then
    Exit;
  if (Victim.ActorFlags and $1000000) <> 0 then
  begin
    Victim.MomX := 0;
    Victim.MomY := 0;
  end;
  Sx := AsI32(Int64(Spot.X) * 65536 + Spot.XFrac);
  Sy := AsI32(Int64(Spot.Y) * 65536 + Spot.YFrac);
  Vx := AsI32(Int64(Victim.X) * 65536 + Victim.XFrac);
  Vy := AsI32(Int64(Victim.Y) * 65536 + Victim.YFrac);
  if (Victim.ActorFlags and $1000) = 0 then
  begin
    Ang := AngleTo(Sx, Sy, Vx, Vy);
    Mass := MassOf(Victim.ThingType);
    Push := (Amount * 8192 * 100) div Mass;
    if (Amount < 40) and (Amount > Victim.Health) then
    begin
      if Victim.HasZ then
        Vz := Victim.Z
      else
      begin
        Sub := FWorld.PointInSubsector(Vx, Vy);
        if (Sub <> nil) and (Sub.Sector <> nil) then
          Vz := Sub.Sector.FloorHeight
        else
          Vz := 0;
      end;
      if Spot.HasZ then
        Sz := Spot.Z
      else
      begin
        Sub := FWorld.PointInSubsector(Sx, Sy);
        if (Sub <> nil) and (Sub.Sector <> nil) then
          Sz := Sub.Sector.FloorHeight
        else
          Sz := 0;
      end;
      if (Vz - Sz > 64 * 65536) and ((Rnd and 1) <> 0) then
      begin
        Ang := Ang + Cardinal($80000000);
        Push := Push * 4;
      end;
    end;
    Victim.MomX := AsI32(Int64(Victim.MomX) + FixedMul(Push, FineCos(Ang)));
    Victim.MomY := AsI32(Int64(Victim.MomY) + FixedMul(Push, FineSin(Ang)));
  end;
  Dec(Victim.Health, Amount);
  if Victim.Health <= 0 then
    ApplyDeath(Victim)
  else
  begin
    if (not Spot.FromPlayer) and (Spot.Source <> nil) and (Spot.Source <> Victim) and
      (Victim.Threshold = 0) then
    begin
      Victim.Target := Spot.Source;
      Victim.Threshold := 100;
    end;
    ApplyPain(Victim);
  end;
end;

procedure TEnemies.RadiusAttack(Spot: TMapThing; Damage: Integer);
var
  I, Ox, Oy, Sx, Sy, Bx, By, TbX, TbY, Xl, Xh, Yl, Yh: Integer;
  Dx, Dy, Dist, Reach: Int64;
  Other: TMapThing;
begin
  if (Spot = nil) or (FWorld = nil) or (Damage <= 0) then
    Exit;
  Sx := AsI32(Int64(Spot.X) * 65536 + Spot.XFrac);
  Sy := AsI32(Int64(Spot.Y) * 65536 + Spot.YFrac);
  if FPlayer <> nil then
  begin
    Dx := Int64(FPlayer.X) - Sx;
    Dy := Int64(FPlayer.Y) - Sy;
    if Dx < 0 then
      Dx := -Dx;
    if Dy < 0 then
      Dy := -Dy;
    if Dx < Dy then
      Dist := Dy
    else
      Dist := Dx;
    Dist := Dist - 16 * 65536;
    if Dist < 0 then
      Dist := 0;
    Dist := Dist shr 16;
    if (Dist < Damage) and (FPlayer.Health > 0) then
      // A_Explode credits thing->target: the skull that shot the barrel.
      // A rocket keeps the shooter in Source. With neither, the bomb itself.
      if Spot.Source <> nil then
        FPlayer.Damage(Damage - Integer(Dist), Sx, Sy, Spot.Source)
      else if Spot.Target <> nil then
        FPlayer.Damage(Damage - Integer(Dist), Sx, Sy, Spot.Target)
      else
        FPlayer.Damage(Damage - Integer(Dist), Sx, Sy, Spot);
  end;
  // P_RadiusAttack walks blocks from low Y to high Y, and each row from low X
  // to high X. Kill jitter follows that order.
  Reach := Int64(Damage) * 65536 + 32 * 65536;
  if not FWorld.MapBlock(AsI32(Sx - Reach), AsI32(Sy - Reach), Xl, Yl) then
  begin
    Xl := 0;
    Xh := 0;
    Yl := 0;
    Yh := 0;
  end
  else
    FWorld.MapBlock(AsI32(Sx + Reach), AsI32(Sy + Reach), Xh, Yh);
  for By := Yl to Yh do
    for Bx := Xl to Xh do
      for I := 0 to FWorld.ThingCount - 1 do
      begin
        Other := FWorld.ThingAt(I);
        if (Other = nil) or (Other = Spot) then
          Continue;
        if (Other.ThingType = 7) or (Other.ThingType = 16) then
          Continue;
        if (Other.Health <= 0) or ((Other.ActorFlags and 4) = 0) then
          Continue;
        Ox := AsI32(Int64(Other.X) * 65536 + Other.XFrac);
        Oy := AsI32(Int64(Other.Y) * 65536 + Other.YFrac);
        if FWorld.MapBlock(Ox, Oy, TbX, TbY) and ((TbX <> Bx) or (TbY <> By)) then
          Continue;
        Dx := Int64(Ox) - Sx;
        Dy := Int64(Oy) - Sy;
        if Dx < 0 then
          Dx := -Dx;
        if Dy < 0 then
          Dy := -Dy;
        if Dx < Dy then
          Dist := Dy
        else
          Dist := Dx;
        Dist := Dist - Other.Radius;
        if Dist < 0 then
          Dist := 0;
        Dist := Dist shr 16;
        if Dist >= Damage then
          Continue;
        if not SeesThing(Other, Spot) then
          Continue;
        Blast(Other, Spot, Damage - Integer(Dist));
      end;
end;

procedure TEnemies.RunAction(Th: TMapThing; Action: Integer);
var
  Px, Py, Keep: Integer;
  GiveUp: Boolean;
begin
  if Th = nil then
    Exit;
  Px := PlayerX;
  Py := PlayerY;
  case Action of
    ACT_Look: Look(Th, FHeardNow);
    ACT_Chase: Chase(Th);
    ACT_FaceTarget:
      if (Th.Target <> nil) and (not Th.Target.Dead) and (Th.Target.Health > 0) then
        Th.Angle := Degrees(Th.X, Th.Y, Th.Target.X, Th.Target.Y)
      else
        Th.Angle := Degrees(Th.X, Th.Y, Px, Py);
    ACT_PosAttack:
      begin
        Hear(Th, 'pistol');
        Hitscan(Th, 1);
      end;
    ACT_CPosAttack:
      begin
        Hear(Th, 'shotgn');
        Hitscan(Th, 1);
      end;
    ACT_CPosRefire, ACT_SpidRefire:
      begin
        // A_CPosRefire / A_SpidRefire. The player has no mobj, so a burst
        // aimed at him keeps a nil target and the sight test uses LookSight.
        if (Th.Target <> nil) and (not Th.Target.Dead) and (Th.Target.Health > 0) then
          Th.Angle := Degrees(Th.X, Th.Y, Th.Target.X, Th.Target.Y)
        else if (FPlayer <> nil) and (FPlayer.Health > 0) then
          Th.Angle := Degrees(Th.X, Th.Y, Px, Py);
        if Action = ACT_SpidRefire then
          Keep := 10
        else
          Keep := 40;
        if Rnd < Keep then
          Exit;
        GiveUp := True;
        if (Th.Target <> nil) and (not Th.Target.Dead) and (Th.Target.Health > 0) then
          GiveUp := not SeesThing(Th, Th.Target)
        else if (Th.Target = nil) and (FPlayer <> nil) and (FPlayer.Health > 0) then
          GiveUp := not LookSight(Th);
        if GiveUp then
          SetState(Th, SeeStateOf(Th.ThingType));
      end;
    ACT_TroopAttack:
      begin
        if (Th.Target <> nil) and (not Th.Target.Dead) and (Th.Target.Health > 0) then
          Th.Angle := Degrees(Th.X, Th.Y, Th.Target.X, Th.Target.Y)
        else
          Th.Angle := Degrees(Th.X, Th.Y, Px, Py);
        if TargetMelee(Th) or ((Th.Target = nil) and InMelee(Th)) then
        begin
          Hear(Th, 'claw');
          if (Th.Target <> nil) and (not Th.Target.Dead) and (Th.Target.Health > 0) then
            FPlayer.Strike(Th.Target, (Rnd mod 8 + 1) * 3,
              AsI32(Int64(Th.X) * 65536 + Th.XFrac), AsI32(Int64(Th.Y) * 65536 + Th.YFrac), Th)
          else
            FPlayer.Damage((Rnd mod 8 + 1) * 3, AsI32(Int64(Th.X) * 65536 + Th.XFrac), AsI32(Int64(Th.Y) * 65536 + Th.YFrac), Th);
        end
        else
        begin
          Hear(Th, 'firsht');
          SpawnBall(Th, 'BAL1', 10, 3, 0);
        end;
      end;
    ACT_SPosAttack:
      begin
        Hear(Th, 'shotgn');
        Hitscan(Th, 3);
      end;
    ACT_SargAttack:
      if InMelee(Th) then
      begin
        Hear(Th, 'claw');
        FPlayer.Damage((Rnd mod 8 + 1) * 3, AsI32(Int64(Th.X) * 65536 + Th.XFrac), AsI32(Int64(Th.Y) * 65536 + Th.YFrac), Th);
      end;
    ACT_FatRaise:
      Hear(Th, 'manatk');
    ACT_FatAttack1:
      begin
        // A_FatAttack1: both shots aim at the target. The second yaws by FATSPREAD.
        SpawnBall(Th, 'MANF', 20, 8, 0, 0);
        SpawnBall(Th, 'MANF', 20, 8, 0, $8000000);
      end;
    ACT_FatAttack2:
      begin
        SpawnBall(Th, 'MANF', 20, 8, 0, 0);
        SpawnBall(Th, 'MANF', 20, 8, 0, -$10000000);
      end;
    ACT_FatAttack3:
      begin
        // FATSPREAD/2 either side of the aim.
        SpawnBall(Th, 'MANF', 20, 8, 0, -$4000000);
        SpawnBall(Th, 'MANF', 20, 8, 0, $4000000);
      end;
    ACT_Explode: RadiusAttack(Th, 128);
    ACT_Fall: Th.ActorFlags := Th.ActorFlags and not 2;
    ACT_XScream: Hear(Th, 'slop');
    ACT_Scream:
      case Th.ThingType of
        3004, 9, 65, 84:
          case Rnd mod 3 of
            0: Hear(Th, 'podth1');
            1: Hear(Th, 'podth2');
          else
            Hear(Th, 'podth3');
          end;
        3001:
          if Rnd mod 2 = 0 then
            Hear(Th, 'bgdth1')
          else
            Hear(Th, 'bgdth2');
        3002, 58: Hear(Th, 'sgtdth');
        3003: Hear(Th, 'brsdth');
        2035: Hear(Th, 'barexp');
      end;
  end;
end;

procedure TEnemies.EnterAttack(Th: TMapThing);
var
  St: Integer;
begin
  if Th = nil then
    Exit;
  St := 0;
  if (Th.Kind = 3) or (Th.Kind = 5) or (Th.Kind = 6) then
    St := MeleeStateOf(Th.ThingType);
  if St <= 0 then
    St := MissileStateOf(Th.ThingType);
  if St <= 0 then
    St := MeleeStateOf(Th.ThingType);
  if St > 0 then
  begin
    Th.Ai := 3;
    SetState(Th, St);
  end;
end;

procedure TEnemies.Drift(Th: TMapThing);
var
  Fx, Fy: Int64;
  Ln: TLine;
  Walk: TBoxWalk;
  Ox, Oy, Nx, Ny: Integer;
  Sub: TSubsector;

  function SideOf(Px, Py: Integer; Line: TLine): Integer;
  var
    Dx, Dy, Left, Right: Integer;
  begin
    if Line.Dx = 0 then
    begin
      if Px <= Line.V1.X then
        Result := Ord(Line.Dy > 0)
      else
        Result := Ord(Line.Dy < 0);
      Exit;
    end;
    if Line.Dy = 0 then
    begin
      if Py <= Line.V1.Y then
        Result := Ord(Line.Dx < 0)
      else
        Result := Ord(Line.Dx > 0);
      Exit;
    end;
    Dx := AsI32(Int64(Px) - Line.V1.X);
    Dy := AsI32(Int64(Py) - Line.V1.Y);
    Left := FixedMul(SHar32(Line.Dy, 16), Dx);
    Right := FixedMul(Dy, SHar32(Line.Dx, 16));
    if Right < Left then
      Result := 0
    else
      Result := 1;
  end;

const
  FRICTION = $E800;
  STOPSPEED = $1000;
begin
  if (Th = nil) or ((Th.MomX = 0) and (Th.MomY = 0)) then
    Exit;
  Ox := AsI32(Int64(Th.X) * 65536 + Th.XFrac);
  Oy := AsI32(Int64(Th.Y) * 65536 + Th.YFrac);
  Fx := Int64(Ox) + Th.MomX;
  Fy := Int64(Oy) + Th.MomY;
  // Missiles resolve their own hit. Everyone else stops dead when the step
  // is blocked, the same as P_XYMovement (no slide for a monster or a corpse).
  if (Th.Ai <> 4) and (Th.Ai <> 7) then
  begin
    Th.StepFX := Integer(Fx - (Fx div 65536) * 65536);
    Th.StepFY := Integer(Fy - (Fy div 65536) * 65536);
    Th.StepDir := 0;
    if Blocked(Th, Integer(Fx div 65536), Integer(Fy div 65536), Ln) then
    begin
      Th.StepDir := -1;
      Th.MomX := 0;
      Th.MomY := 0;
      Exit;
    end;
    Th.StepDir := -1;
  end;
  Th.X := Integer(Fx div 65536);
  Th.Y := Integer(Fy div 65536);
  Th.XFrac := Integer(Fx - Int64(Th.X) * 65536);
  Th.YFrac := Integer(Fy - Int64(Th.Y) * 65536);
  Nx := AsI32(Fx);
  Ny := AsI32(Fy);
  // P_TryMove trips a walk line only when the center changes side.
  // The corpse that starts the lift slides, it does not take a chase step.
  if (FSpecials <> nil) and (FWorld <> nil) then
  begin
    FWorld.StartBoxWalk(Walk, AsI32(Int64(Nx) - Th.Radius), AsI32(Int64(Ny) - Th.Radius),
      AsI32(Int64(Nx) + Th.Radius), AsI32(Int64(Ny) + Th.Radius));
    while FWorld.NextBoxLine(Walk, Ln) do
    begin
      if (Ln.Special <> 4) and (Ln.Special <> 10) and (Ln.Special <> 88) and
        (Ln.Special <> 39) and (Ln.Special <> 97) and (Ln.Special <> 125) and
        (Ln.Special <> 126) then
        Continue;
      if not BoxStraddles(Nx, Ny, Th.Radius, Ln) then
        Continue;
      if SideOf(Ox, Oy, Ln) <> SideOf(Nx, Ny, Ln) then
        if FSpecials.MonsterCross(Ln, Th, SideOf(Ox, Oy, Ln)) then
          Break;
    end;
  end;
  // A corpse sliding off a step keeps its momentum. Friction starts only
  // once the centre sector is the floor the body is actually resting on.
  if ((Th.ActorFlags and $100000) <> 0) and
    ((Th.MomX > 16384) or (Th.MomX < -16384) or (Th.MomY > 16384) or (Th.MomY < -16384)) then
  begin
    Sub := FWorld.PointInSubsector(Nx, Ny);
    if (Sub <> nil) and (Sub.Sector <> nil) and
      (BoxFloor(FWorld, Nx, Ny, Th.Radius) <> Sub.Sector.FloorHeight) then
      Exit;
  end;
  if (Abs(Th.MomX) < STOPSPEED) and (Abs(Th.MomY) < STOPSPEED) then
  begin
    Th.MomX := 0;
    Th.MomY := 0;
  end
  else
  begin
    Th.MomX := FixedMul(Th.MomX, FRICTION);
    Th.MomY := FixedMul(Th.MomY, FRICTION);
  end;
end;

procedure TEnemies.Fall(Th: TMapThing);
var
  FloorH, Z, Fx, Fy: Integer;
const
  GRAVITY = 65536;
begin
  if (Th = nil) or (FWorld = nil) or Th.Floats or not Th.HasZ then
    Exit;
  if (Th.Ai = 4) or (Th.Ai = 7) or (Th.Ai = 5) then
    Exit;
  if (Th.ActorFlags and $200) <> 0 then
    Exit;
  Fx := AsI32(Int64(Th.X) * 65536 + Th.XFrac);
  Fy := AsI32(Int64(Th.Y) * 65536 + Th.YFrac);
  FloorH := BoxFloor(FWorld, Fx, Fy, Th.Radius);
  Z := AsI32(Int64(Th.Z) + Th.MomZ);
  if Z <= FloorH then
  begin
    if Th.MomZ < 0 then
      Th.MomZ := 0;
    Th.Z := FloorH;
  end
  else
  begin
    Th.Z := Z;
    if Th.MomZ = 0 then
      Th.MomZ := -2 * GRAVITY
    else
      Th.MomZ := Th.MomZ - GRAVITY;
  end;
end;

procedure TEnemies.ApplyPain(Th: TMapThing);
var
  St, Roll: Integer;
begin
  if (Th = nil) or (Th.Health <= 0) then
    Exit;
  Th.Reaction := 0;
  // P_DamageMobj always draws the pain chance, even when painstate is S_NULL
  // (a barrel). Short-circuiting on the state skipped that draw on DEMO1 tic 212.
  Roll := Rnd;
  St := PainStateOf(Th.ThingType);
  if (St > 0) and (Roll < PainChanceOf(Th.ThingType)) then
  begin
    Th.JustHit := True;
    if Th.Ai = 8 then
      Th.Ai := 2;
    SetState(Th, St);
  end
  else if Th.Ai = 1 then
    Wake(Th);
end;

procedure TEnemies.ApplyDeath(Th: TMapThing);
var
  St, Here, Drop: Integer;

  procedure DropItem(Kind: Integer);
  var
    Item: TMapThing;
    Spr: string;
    Frame, Height, Flags, Radius, Hp: Integer;
  begin
    if (FWorld = nil) or (Kind <= 0) then
      Exit;
    Item := TMapThing.Create;
    Item.X := Th.X;
    Item.Y := Th.Y;
    Item.XFrac := Th.XFrac;
    Item.YFrac := Th.YFrac;
    Item.ThingType := Kind;
    Item.Options := 7;
    Item.Angle := 0;
    Item.FrameUse := 0;
    Item.SprName := '';
    Item.Dead := False;
    Item.Ai := 0;
    Item.State := 0;
    Item.HasZ := False;
    Item.LastLook := Rnd mod 4;
    Item.JustAttacked := False;
    Item.JustHit := False;
    if ThingInfo(Kind, Spr, Frame, Height, Flags, Radius, Hp) then
    begin
      Item.ActorFlags := Flags or $20000;
      Item.Radius := Radius;
      Item.BodyHeight := Height;
      Item.SprFrame := Frame;
    end
    else
      Item.ActorFlags := $20001;
    FWorld.AddThing(Item);
  end;

begin
  if Th = nil then
    Exit;
  St := DeathStateOf(Th.ThingType);
  case Th.ThingType of
    3004: if Th.Health < -20 then St := 194;
    9: if Th.Health < -30 then St := 227;
    3001: if Th.Health < -60 then St := 462;
    65: if Th.Health < -70 then St := 429;
    84: if Th.Health < -50 then St := 749;
  end;
  Th.Health := 0;
  Th.Dead := True;
  Th.ActorFlags := Th.ActorFlags and not (4 or $4000 or $1000000);
  if Th.ThingType <> 3006 then
    Th.ActorFlags := Th.ActorFlags and not $200;
  Th.ActorFlags := Th.ActorFlags or $400 or $100000;
  if Th.BodyHeight > 0 then
    Th.BodyHeight := Th.BodyHeight div 4;
  if St > 0 then
  begin
    Th.Ai := 0;
    SetState(Th, St);
    Here := Th.State;
    if (Here = St) and (Th.Tics > 0) then
    begin
      Th.Tics := Th.Tics - (Rnd and 3);
      if Th.Tics < 1 then
        Th.Tics := 1;
    end;
  end
  else
    Th.Ai := 6;
  Drop := 0;
  case Th.ThingType of
    3004, 84: Drop := 2007;
    9: Drop := 2001;
    65: Drop := 2002;
  end;
  if Drop <> 0 then
    DropItem(Drop);
end;

procedure TEnemies.Tick(Heard: Boolean);
var
  I, N: Integer;
  Th: TMapThing;
begin
  if (FWorld = nil) or (FPlayer = nil) then
    Exit;
  Inc(FTime);
  FHeardNow := Heard;
  if Heard then
    Alert;
  N := FWorld.ThingCount;
  for I := 0 to N - 1 do
  begin
    Th := FWorld.ThingAt(I);
    if Th = nil then
      Continue;
    if Th.Ai = 5 then
    begin
      FlySkull(Th);
      Continue;
    end;
    if Th.Ai = 8 then
    begin
      if (Th.MomX <> 0) or (Th.MomY <> 0) then
        Drift(Th);
      Dec(Th.Tics);
      if Th.Tics <= 0 then
        LaunchSkull(Th);
      Continue;
    end;
    if (Th.Ai = 4) or (Th.Ai = 7) then
      Continue;
    if (Th.MomX <> 0) or (Th.MomY <> 0) then
      Drift(Th);
    if not Th.Floats then
      Fall(Th);
    if Th.State > 0 then
    begin
      FUsed := False;
      if Th.Tics <> -1 then
      begin
        Dec(Th.Tics);
        if Th.Tics <= 0 then
          SetState(Th, StateNext(Th.State));
      end;
      Continue;
    end;
    if Th.Ai = 6 then
    begin
      AdvanceDeath(Th);
      Continue;
    end;
    if Th.Dead or (Th.Health <= 0) or (Th.Ai = 0) then
      Continue;
    FUsed := False;
    if Th.Ai = 1 then
    begin
      Dec(Th.Tics);
      if Th.Tics > 0 then
        Continue;
      Look(Th, Heard);
      if Th.Ai = 1 then
      begin
        if (Th.ThingType <> 3005) and (Th.ThingType <> 71) then
        begin
          if Th.FrameUse = 0 then
            Th.FrameUse := 1
          else
            Th.FrameUse := 0;
        end;
        Th.Tics := StandPeriod(Th.ThingType);
      end
      else if Th.Ai = 2 then
      begin
        Chase(Th);
        if Th.Ai = 2 then
          Th.Tics := RunPeriod(Th.ThingType);
      end;
    end
    else if Th.Ai = 2 then
    begin
      Dec(Th.Tics);
      if Th.Tics > 0 then
        Continue;
      Chase(Th);
      if Th.Ai = 2 then
        Th.Tics := RunPeriod(Th.ThingType);
    end
    else if Th.Ai = 3 then
      Attack(Th)
    else if Th.Ai = 5 then
      FlySkull(Th)
    else
      Chase(Th);
  end;
  if FSpecials <> nil then
    FSpecials.TickLights;
  N := FWorld.ThingCount;
  for I := 0 to N - 1 do
  begin
    Th := FWorld.ThingAt(I);
    if (Th <> nil) and ((Th.Ai = 4) or (Th.Ai = 7)) then
      TickMissile(Th);
  end;
end;

end.
