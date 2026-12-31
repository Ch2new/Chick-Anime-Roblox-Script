"""Stand-ins so every module can be run before the others are done."""
from common import *
def _e(n, c, r, col, mat):
    o = ellipsoid(n, c, r); paint(o, lambda *_: PAL[col]); assign(o, mat); return o
def body():
    return [_e("KL_Body",(0,.05,.70),(.68,.70,.56),"brown","Feather"), _e("KL_Neck",(0,-.21,1.3),(.27,.27,.32),"pink","Skin"),
        _e("KL_Wing_L",(.66,.18,.77),(.1,.34,.24),"brown_dark","Feather"), _e("KL_Wing_R",(-.66,.18,.77),(.1,.34,.24),"brown_dark","Feather"),
        _e("KL_Tail",(0,.84,1.2),(.25,.25,.34),"brown_dark","Feather")]
def head():
    o=[_e("KL_Head",(0,-.26,1.78),(.47,.44,.42),"brown","Feather"),_e("KL_BeakUpper",(0,-.72,1.70),(.1,.12,.06),"beak","Beak"),
       _e("KL_BeakLower",(0,-.70,1.64),(.08,.1,.04),"beak_dark","Beak"),_e("KL_Comb",(0,-.24,2.24),(.07,.26,.17),"comb","Comb"),
       _e("KL_Wattle",(0,-.66,1.53),(.08,.05,.09),"comb","Comb")]
    for s,x in (("L",1),("R",-1)):
        o.append(_e("KL_Eye_"+s,(x*.21,-.60,1.80),(.12,.08,.15),"eye","Eye"))
        o.append(_e("KL_Lid_"+s,(x*.21,-.59,1.89),(.13,.09,.08),"brown_light","Feather"))
    return o
def legs():
    o=[]
    for s,x in (("L",1),("R",-1)):
        o.append(_e("KL_Leg_"+s,(x*.24,.03,.2),(.09,.09,.16),"beak","Beak")); o.append(_e("KL_Foot_"+s,(x*.24,-.05,.05),(.13,.2,.05),"beak","Beak"))
    return o
