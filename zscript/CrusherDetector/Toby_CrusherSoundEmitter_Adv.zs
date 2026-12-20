class Toby_CrusherSoundEmitter : Actor
{
    int crusherState; // 0 = idle/paused/none, 1 = going down, 2 = going up
    double lastCeilZ;
    Sector lastSector;

    // Virtual properties so child classes can easily swap sounds and behavior
    virtual string GetDownSound()   { return "crusher/down"; }
    virtual string GetUpSound()     { return "crusher/up"; }
    virtual string GetImpactSound() { return "crusher/impact"; }
    virtual int GetSoundFlags()     { return 0; }
    virtual double GetImpactVolume() { return 1.0; }
    virtual void ApplyDynamicAudio(double ceilZ) {}

    Default
    {
        +NOBLOCKMAP
        +NOGRAVITY
        +NOINTERACTION
        +DONTSPLASH
        Radius 64;
        Height 8;
    }

    override void Tick()
    {
        if (!master || master.health <= 0)
        {
            A_StopSound(CHAN_BODY);
            Destroy();
            return;
        }

        super.Tick();
        UpdateCrusherAudio(CurSector, Pos.XY);
    }

    void UpdateCrusherAudio(Sector targetSec, Vector2 checkPos)
    {
        int newState = 0;

        if (targetSec)
        {
            double ceilZ = targetSec.ceilingplane.ZAtPoint(checkPos);
            double floorZ = targetSec.floorplane.ZAtPoint(checkPos);

            SetZ(ceilZ - Height);

            if (targetSec.ceilingdata)
            {
                let ceil = Ceiling(targetSec.ceilingdata);
                if (ceil && ceil.IsCrusher() && targetSec == lastSector)
                {
                    if (ceilZ < lastCeilZ - 0.01)
                    {
                        newState = 1; // Going down
                    }
                    else if (ceilZ > lastCeilZ + 0.01)
                    {
                        newState = 2; // Going up
                    }
                }
            }

            // Play one-shot impact if the crusher just finished moving down near the floor
            if (targetSec == lastSector && crusherState == 1 && newState != 1)
            {
                if (ceilZ <= floorZ + 16.0)
                {
                    A_StartSound(
                        GetImpactSound(), 
                        CHAN_5, 
                        CHANF_OVERLAP | GetSoundFlags(), 
                        GetImpactVolume()
                    );
                }
            }

            // Update looping movement audio when state changes
            if (newState != crusherState)
            {
                if (newState == 1)
                {
                    A_StartSound(GetDownSound(), CHAN_BODY, CHANF_LOOPING | GetSoundFlags());
                }
                else if (newState == 2)
                {
                    A_StartSound(GetUpSound(), CHAN_BODY, CHANF_LOOPING | GetSoundFlags());
                }
                else
                {
                    A_StopSound(CHAN_BODY);
                }
                crusherState = newState;
            }

            // Continuously modulate volume/pitch while a movement sound is active
            if (crusherState != 0)
            {
                ApplyDynamicAudio(ceilZ);
            }

            lastCeilZ = ceilZ;
            lastSector = targetSec;
        }
        else
        {
            if (crusherState != 0)
            {
                A_StopSound(CHAN_BODY);
                crusherState = 0;
            }
            lastSector = null;
        }
    }

    override void OnDestroy()
    {
        A_StopSound(CHAN_BODY);
        super.OnDestroy();
    }

    States
    {
        Spawn:
            TNT1 A -1;
            Stop;
    }
}

// Secondary emitter positioned directly above the player with CVar-driven audio scaling
class Toby_CrusherAlertEmitter : Toby_CrusherSoundEmitter
{
    override string GetDownSound()   { return "crusher/alert_down"; }
    override string GetUpSound()     { return "crusher/alert_down"; }
    override string GetImpactSound() { return "crusher/impact"; }
    override int GetSoundFlags()     { return 0; } // Use CHANF_LOCAL if only the local player should hear it

    Default
    {
        Radius 16;
    }

    // Helper to fetch the user's volume CVar safely
    double GetUserAlertVolume()
    {
        if (master && master.player)
        {
            CVar volCvar = CVar.GetCVar("toby_crusher_alert_vol", master.player);
            if (volCvar)
            {
                return clamp(volCvar.GetFloat(), 0.0, 2.0);
            }
        }
        return 1.0;
    }

    override double GetImpactVolume()
    {
        return clamp(GetUserAlertVolume(), 0.0, 1.0);
    }

    override void ApplyDynamicAudio(double ceilZ)
    {
        if (!master) return;

        double playerHeadZ = master.Pos.Z + master.Height;
        double clearance = ceilZ - playerHeadZ;

        double maxAlertDist = 128.0;
        double urgency = clamp(1.0 - (clearance / maxAlertDist), 0.0, 1.0);

        // Apply user volume multiplier from CVARINFO
        double userVol = GetUserAlertVolume();
        double dynVolume = clamp((0.35 + (0.65 * urgency)) * userVol, 0.0, 1.0);

        // Apply pitch scaling only if the user hasn't disabled it
        double dynPitch = 1.0;
        if (master.player)
        {
            CVar pitchCvar = CVar.GetCVar("toby_crusher_alert_pitch", master.player);
            if (!pitchCvar || pitchCvar.GetBool())
            {
                dynPitch = 1.0 + (0.5 * urgency);
            }
        }

        A_SoundVolume(CHAN_BODY, dynVolume);
        A_SoundPitch(CHAN_BODY, dynPitch);
    }

    override void Tick()
    {
        if (!master || master.health <= 0)
        {
            A_StopSound(CHAN_BODY);
            Destroy();
            return;
        }

        Actor.Tick();

        double r = master.Radius;
        Vector2 offsets[5];
        offsets[0] = (0, 0);   // Center
        offsets[1] = (-r, -r); // Bottom-Left
        offsets[2] = (r, -r);  // Bottom-Right
        offsets[3] = (-r, r);  // Top-Left
        offsets[4] = (r, r);   // Top-Right

        Sector activeCrusherSec = null;
        Vector2 activeCheckPos = master.Pos.XY;
        double lowestCeilZ = 999999.0;

        for (int i = 0; i < 5; i++)
        {
            Vector2 pt = master.Pos.XY + offsets[i];
            Sector sec = Level.PointInSector(pt);

            if (sec && sec.ceilingdata)
            {
                let ceil = Ceiling(sec.ceilingdata);
                if (ceil && ceil.IsCrusher())
                {
                    double cZ = sec.ceilingplane.ZAtPoint(pt);
                    if (cZ < lowestCeilZ)
                    {
                        lowestCeilZ = cZ;
                        activeCrusherSec = sec;
                        activeCheckPos = pt;
                    }
                }
            }
        }

        if (!activeCrusherSec)
        {
            activeCrusherSec = master.CurSector;
            activeCheckPos = master.Pos.XY;
        }

        UpdateCrusherAudio(activeCrusherSec, activeCheckPos);
    }
}
