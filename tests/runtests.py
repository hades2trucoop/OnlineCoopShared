"""Run the Lua simulation suites with a plain Lua 5.2 binary (no lupa needed).
usage: runtests.py MOD_DIR TESTS_DIR SCRIPTS_DIR LUA52 [test ...]"""
import sys,re,subprocess,tempfile
from pathlib import Path
mod,tests,scripts,lua=map(lambda p:Path(p).resolve(),sys.argv[1:5]); only=sys.argv[5:]
def rd(p): return p.read_text(encoding='utf-8-sig')
files={p.relative_to(mod).as_posix():rd(p) for p in mod.rglob('*.lua')}
files.setdefault('net/steam.lua',rd(tests/'legacy/steam.lua'))
source = (scripts/'EnemyAILogic.lua').read_text(encoding='utf-8-sig')
for name in ['SelectWeapon','ReachedAIStageEnd','DoAttack','AIFireWeapon','GetTargetId','DoWeaponFire','ProcessFireProjecile','AIFireProjectile','GetWeaponAIData']:
    files[name] = re.search(r'^function '+name+r'\(.*?^end\b', source, re.S|re.M).group()
for script,names in [('EnemyAILogic',['HandleSpawnerBurst','ProcessAttackSlots','ClearLootDrops']),('EncounterLogic',['HandleHazardSpawns','HandleTrapChain'])]:
    src=(scripts/(script+'.lua')).read_text(encoding='utf-8-sig')
    for name in names:
        files[name]=re.search(r'^function '+name+r'\(.*?^end\b',src,re.S|re.M).group()
combat = (scripts/'CombatLogic.lua').read_text(encoding='utf-8-sig')
files['AIHealthThresholdReached'] = re.search(r'^function AIHealthThresholdReached\(.*?^end\b',combat,re.S|re.M).group()
for name in ['HasLastStand','CheckLastStand','PlayerLastStandHeal']:
    files[name] = re.search(r'^function '+name+r'\(.*?^end\b',combat,re.S|re.M).group()
files['projectileP'] = (scripts/'ProjectileData_EnemyP.lua').read_text(encoding='utf-8-sig')
files['projectileI'] = (scripts/'ProjectileData_EnemyI.lua').read_text(encoding='utf-8-sig')
files['weapon'] = (scripts/'WeaponData_Guard.lua').read_text(encoding='utf-8-sig')
for name in ['LightRanged','Hecate','Chronos']:
    files[name] = (scripts/('WeaponData_'+name+'.lua')).read_text(encoding='utf-8-sig')
for name in ["Scylla","InfestedCerberus","Polyphemus","Eris","Prometheus","TyphonTail","TyphonHead"]:
    prefix='EnemyData_' if name in ('TyphonHead','TyphonTail') else 'WeaponData_'
    data=(scripts/(prefix+name+'.lua')).read_text(encoding='utf-8-sig')
    files[name]=data[data.index('WeaponSetData ='):] if name in ('TyphonHead','TyphonTail') else data

# Test dependencies are read locally and never included in a release.
parts=[]
for filename, names in [
    ('RoomLogic', ['ShipsEncounterSetup','UseShipWheel']),
    ('RewardLogic', ['ChooseRoomReward','IsRoomRewardEligible'])]:
    text=rd(scripts/(filename+'.lua'))
    for name in names:
        m=re.search(r'^function '+name+r'\s*\(.*?^end\b',text,re.M|re.S)
        if not m: raise ValueError("Missing local game function "+name)
        parts.append(m.group())
files['wheel_local']='\n'.join(parts)
files['Siren']=rd(scripts/'WeaponData_Siren.lua')
extra=['Automaton', 'Bloodless', 'BrokenHearted', 'Carrion', 'Charybdis', 'Corrupted', 'Crawler', 'Devotion', 'Dragon', 'Drunk', 'Eagle', 'Elemental', 'FishSwarmer', 'Fishman', 'FogEmitter', 'Harpy', 'Lamia', 'Lovesick', 'Lycan', 'Mage', 'Medea', 'Mourner', 'Mudman', 'Radiator', 'Satyr', 'Scimiterror', 'Screamer', 'Sheep', 'SiegeVines', 'Stickler', 'Swab', 'Swarmer', 'Talos', 'Thug', 'Traps', 'Treant', 'Turtle', 'Vampire', 'WaterElemental', 'WaterUnit', 'Zagreus', 'Zombie']
for n in extra: files['x_'+n]=rd(scripts/f'WeaponData_{n}.lua')

if 'game/vows.lua' in files:
    order=re.search(r'^ShrineUpgradeOrder =.*?^}',rd(scripts/'ShrineData.lua'),re.M|re.S).group()
    meta=rd(scripts/'MetaUpgradeData.lua')
    entries=[re.search(r'^\t'+name+r' =\s*\{.*?^\t\},',meta,re.M|re.S).group() for name in re.findall(r'"(\w+)"',order)]
    files['vow_local']=order+'\nEnemySets={} MetaUpgradeData={\n'+'\n'.join(entries)+'\n}\n'
    for name in ['GetTotalSpentShrinePoints','ShrineUpgradeExtractValues','GetNumShrineUpgrades','GetShrineUpgradeChangeValue','GetMaxShrinePoints']:
        files['vow_local']+=re.search(r'^function '+name+r'\(.*?^end\b',rd(scripts/'ShrineLogic.lua'),re.M|re.S).group()+'\n'
import os
os.chdir(tests)
bad=0
for test in sorted(tests.glob('*.lua')):
    if only and test.name not in only:continue
    if sys.argv[4]=='lupa':
        from lupa.lua52 import LuaRuntime
        vm=LuaRuntime(register_eval=False,register_builtins=False)
        vm.globals().verifyGuard=True
        vm.globals().files=vm.table_from(files)
        try: vm.execute(rd(test),name='@'+test.name)
        except Exception as err:
            print('FAIL',test.name,err)
            bad+=1
            continue
    else:
        with tempfile.TemporaryDirectory() as tmp:
            d=Path(tmp)
            out=['files={} verifyGuard=true']+[f'files["{n}"]=[=====[\n{c}]=====]' for n,c in files.items()]
            (d/'go.lua').write_text('\n'.join(out)+'\n'+rd(test),encoding='utf-8')
            result=subprocess.run([lua,str(d/'go.lua')],cwd=tests)
            if result.returncode:
                print('FAIL',test.name)
                bad+=1
                continue
    print('PASS',test.name,flush=True)
sys.exit(bool(bad))

