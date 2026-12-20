class Toby_CrusherDetectorHandler : EventHandler
{
    // 0 = Front, 1 = Left, 2 = Right, 3 = Rear, 4 = Overhead Alert
    const DIR_COUNT = 5;
    const OVERHEAD_INDEX = 4;

    Actor emitters[MAXPLAYERS][DIR_COUNT];

    override void WorldTick()
    {
        static const double angleOffsets[] = { 0.0, 90.0, -90.0, 180.0 };

        for (int i = 0; i < MAXPLAYERS; i++)
        {
            PlayerInfo p = players[i];
            Actor pawn = playeringame[i] ? p.mo : null;

            if (!pawn || pawn.health <= 0 || pawn.player != p)
            {
                DestroyPlayerEmitters(i);
                continue;
            }

            // Check if the player has disabled the overhead alert emitter
            bool alertEnabled = true;
            CVar enableCvar = CVar.GetCVar("toby_crusher_alert_enable", p);
            if (enableCvar)
            {
                alertEnabled = enableCvar.GetBool();
            }

            for (int dir = 0; dir < DIR_COUNT; dir++)
            {
                // Destroy or skip spawning the overhead emitter when toggled off
                if (dir == OVERHEAD_INDEX && !alertEnabled)
                {
                    if (emitters[i][dir])
                    {
                        emitters[i][dir].Destroy();
                    }
                    continue;
                }

                if (!emitters[i][dir])
                {
                    class<Actor> spawnClass = (dir == OVERHEAD_INDEX) 
                        ? "Toby_CrusherAlertEmitter" 
                        : "Toby_CrusherSoundEmitter";

                    emitters[i][dir] = Actor.Spawn(spawnClass, pawn.Pos, NO_REPLACE);
                    if (emitters[i][dir])
                    {
                        emitters[i][dir].master = pawn;
                    }
                }

                if (emitters[i][dir])
                {
                    if (dir == OVERHEAD_INDEX)
                    {
                        emitters[i][dir].SetOrigin((pawn.Pos.X, pawn.Pos.Y, pawn.Pos.Z + pawn.Height), true);
                        emitters[i][dir].angle = pawn.angle;
                    }
                    else
                    {
                        UpdateEmitterPosition(pawn, emitters[i][dir], angleOffsets[dir]);
                    }
                }
            }
        }
    }

    void DestroyPlayerEmitters(int playerIndex)
    {
        for (int dir = 0; dir < DIR_COUNT; dir++)
        {
            if (emitters[playerIndex][dir])
            {
                emitters[playerIndex][dir].Destroy();
            }
        }
    }

    void UpdateEmitterPosition(Actor pawn, Actor emitter, double angleOffset)
    {
        double maxDistance = 64.0;
        double startZ = pawn.height * 0.1;
        double pullBack = 16.0;
        double checkAngle = pawn.angle + angleOffset;

        FLineTraceData trace;
        bool hit = pawn.LineTrace(
            checkAngle,
	        maxDistance,
	        0.0,
	        TRF_THRUACTORS,
	        offsetz: startZ,
	        data: trace
	        );
	Vector3 targetPos = trace.HitLocation;
	if (hit)
	{
		targetPos -= trace.HitDir * pullBack;
	}
	emitter.SetOrigin(targetPos, true);
	emitter.angle = checkAngle;
	}
}