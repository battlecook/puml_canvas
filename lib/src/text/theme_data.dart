// Looks of PlantUML's themes, measured on the drawings it makes with them.
//
// The first line of a theme has the settings that are not styles: room around
// diagrams by kind, padding (`P`) and margin (`M`) of participants, resolution
// (`D`), radius and font size of the letters of classes (`O`), and the colours
// of `$success`, `$failure` and `$warning`.
//
// Every other line lists selectors and their look: fill (`F`), line (`S`), its
// width (`W`), corners (`R`), shadow (`H`), padding (`P`), margin (`G`), and colour (`C`), size (`Z`),
// style (`Y`) and name (`N`) of the font. `x/` stands for a diagram type, a `+`
// for elements with others inside, and `*` for [themedSelectors].

const themeData = <String, String>{
  'amiga': r'''
d5 a-5 m-5 w-5 j-5 g5 e-5 r-5 q0,5 P5 M10 O9,17
document:F0B58A8
*:CFFF NVerdana
component,rectangle,node,database,folder,frame,cloud,artifact,storage,card,queue,hexagon,person,agent,collections,file,actor,control,entity,usecase,interface,action,process,package,label,note,class,object,map,json,state,s/branch,s/diamond,q/participant,q/group,q/reference,q/box,a/activity,a/partition,a/swimlane,mainframe,m/node,w/node,j/node,n/server:F0B58A8 SFFF W1
stack,j/highlight,g/undone,g/closed,t/concise:F0B58A8
boundary,q/lifeline,a/end,w/arrow,t/:SFFF W1
arrow,visibilityicon,m/arrow,j/arrow,r/:SFFF
spotclass,spotinterface,spotenum,spotabstractclass,spotannotation,a/activitybar:FFFF SFFF
s/start,s/end,q/activation,a/start,a/stop,g/milestone,g/timeline,n/network,n/group,e/:F0B58A8 SFFF
s/fork,s/syncbar:FFFF
q/groupheader,q/referenceheader:FFFF S- W0 C0B58A8
q/separator:FFFF SFFF W1 C0B58A8
title:Z22
legend:F- SFFF
g/task:F0B58A8 SFFF G5
g/separator:FFFF SFFF C0B58A8 Ybold
g/arrow:W1''',
  'aws-orange': r'''
q0,5 P15 M40 D100 $1D8102,D13212,EC7211 O10,12
document:F-
*:C4E5D6C NVerdana
component,collections:FF18E3E-EC7211 SEC7211 W1 R8 CFFF Z12
rectangle:F- S4E5D6C W2 R8 Z12
node:F- SABB6C2 W1 CABB6C2 Z12
database,actor,control,entity:FF18E3E-EC7211 SEC7211 W1 Z12
folder:FEEE SEC7211 W2 R12 CEC7211 Z12
frame:FEEE S0073BB W2 R8 C0073BB Z12
cloud:F- S4E5D6C W1 Z12
artifact:F4E5D6C S3E4A56 W1 R8 CABB6C2 Z12
storage:FEC7211 SBD5B0E W1 CFFF Z12
card,note:F0073BB S005C96 W1 R8 CFFF Z12
queue:FF18E3E-EC7211 SEC7211 W1 CFFF Z12
stack:FF18E3E-EC7211 R8 CFFF Z12
hexagon,label:FF18E3E-EC7211 SEC7211 W1 R8 C000 Z12
person,action,process:FFFF-EEE SEEE W1 C000 Z12
agent:FEC7211 SF18E3E W1 R8 Z12
file:FEEE SABB6C2 W1 R8 Z12
boundary:SEC7211 W1 Z12
usecase:FF18E3E-EC7211 SEC7211 W2 CFFF Z12
interface:FA7280E SD13212 W1 Z12
package:F- S4E5D6C W2 R12 Z12
arrow:SEC7211 W3 Z12
node+:S4E5D6C
database+,storage+,component+:F- S4E5D6C
class,object:FF18E3E-EC7211 SEC7211 W1 R8 CFFF Z11
map,q/participant:FF18E3E-EC7211 SEC7211 R8 CFFF Z12
json:R8 C000 Z12
class.header:FF18E3E-EC7211
stereotype:CFFF Z11
spotclass:FFFF SBEBEBE C000
spotinterface:FEC4624 SA7280E
spotenum:FF18E3E SBD5B0E
spotabstractclass:F239B02 S176702
spotannotation:F008AE0 S005C96
state:FF18E3E-EC7211 SEC7211 R8 Z11
s/start:F0073BB
s/end,a/end:S0073BB
s/branch,s/diamond:FEEE SBEBEBE
s/fork,s/syncbar:F1D8102
q/actor,q/boundary,q/control,q/entity,q/database,q/collections,q/queue:W0.5
q/lifeline:SABB6C2
q/activation:F8191A3
q/group:S4E5D6C R8 Z12
q/groupheader:S4E5D6C C0073BB Z12
q/separator:F4E5D6C S4E5D6C R8 CABB6C2 Z12
q/reference:S4E5D6C R8
q/referenceheader:S4E5D6C Z12
q/box:F- S4E5D6C R8 Z12
q/delay:Z12
a/activity:FF18E3E-EC7211 SEC7211 R8 CFFF
a/diamond:FEEE SBEBEBE C4E5D6C Z12
a/circle:FF1F1F1 S181818
a/start:F0073BB S222
a/stop:F222 S222
a/activitybar:F1D8102 S1D8102
a/partition:SEC7211 R8 CEC7211 Z12
a/swimlane:FFFF-EEE S0073BB W2 CEC7211 Z12
title:FFFF-EEE SEEE W1 R8 H0 CEC7211 Z20
legend:F- SBEBEBE R8
header,footer:C888
caption:C000
mainframe:F- R8 C000
m/node:FF18E3E-EC7211 SBD5B0E W1 R20 P15 CFFF Z12
m/arrow:SBD5B0E
w/node:FF18E3E-EC7211 SBD5B0E W1 R20 P15 CFFF
w/arrow:SBD5B0E W1
j/node,j/highlight,r/:C000 N
g/task:FF18E3E-EC7211 SFFF R8 P6 G10 CFFF Z12
g/milestone:FFFF SBEBEBE C0073BB Z16 Yitalic
g/separator:FFFF-EEE SEEE Z12
g/timeline:FEEE Z12
g/closed:FBD5B0E CFFF
n/network:FF18E3E-EC7211 SFFF CBD5B0E
n/server:FF18E3E-EC7211 R8 CFFF
n/group:FFFF S8191A3
t/:C333 Z12
e/:C000 Z12''',
  'black-knight': r'''
d10 g10 q5,10 P15 M40 D100 $0F0,F00,FF8000 O10,12
document:F-
*:CFFF200 NVerdana
component,collections,q/participant:F3A3A3A-262626 S262626 W1 R8 Z12
rectangle:F- S262626 W2 R8 Z12
node,cloud:F- S3A3A3A W1 Z12
database:F- S262626 W1 Z12
folder:F565656 SFF8000 W2 R12 CFF8000 Z12
frame:F565656 S0060A8 W2 R8 C0060A8 Z12
artifact:F565656-3A3A3A SFFF200 W1 R8 Z12
storage:FF93-C60 SC60 W1 C222 Z12
card:F0073CA-004D86 S004D86 W1 R8 CFFF Z12
queue,actor,control,entity:F3A3A3A-262626 S262626 W1 Z12
stack:F3A3A3A-262626 R8 Z12
hexagon,label:F3A3A3A-262626 S262626 W1 R8 C303030 Z12
person,action,process:F565656-484848 S3A3A3A W1 C303030 Z12
agent:FFF8000 SF93 W1 R8 C484848 Z12
file:F565656-3A3A3A S0060A8 W1 R8 CFEFEFE Z12
boundary,t/:S262626 W1 Z12
usecase:F3A3A3A-262626 S262626 W2 Z12
interface:FC00 SF00 W1 C484848 Z12
package:F- S262626 W2 R12 Z12
note:F0060A8 S004D86 W1 R8 CFFF Z12
arrow:S303030 W3 CFFF Z12
node+,cloud+,visibilityicon,a/stop,j/arrow:S262626
storage+:F- S262626
component+,a/circle,g/undone,t/concise:F-
class:F3A3A3A-262626 S262626 W1 R8 Z11
object,state:F3A3A3A-262626 S262626 W1 R8 CFEFEFE Z11
map,json:F- S262626 W1 R8 Z12
class.header:F3A3A3A-484848
stereotype:Z11
spotclass:F3A3A3A S565656
spotinterface:FF33 SC00
spotenum:FF93 SC60
spotabstractclass:F3F3 S0C0
spotannotation:F0073CA S004D86
s/start,a/start:F0060A8 S262626
s/end:F- S0060A8
s/branch,s/diamond:F565656-3A3A3A S3A3A3A W1
s/fork,s/syncbar:F0F0
q/lifeline:S484848 W1
q/activation:F3A3A3A S262626
q/group:S262626 W1 R8 C484848 Z12
q/groupheader:F484848 S- W0 C0060A8 Z12
q/separator:F484848 S484848 R8 Z12
q/reference:S484848 W1 R8 CFEFEFE
q/referenceheader:F484848 S- W0 CFEFEFE Z12
q/box:F- S484848 W1 R8 C484848 Z12
q/delay:C484848 Z12
a/activity,n/server:F3A3A3A-262626 S262626 W1 R8
a/diamond:F565656-3A3A3A S3A3A3A CFEFEFE Z12
a/end:S0060A8 W1
a/activitybar:F0F0 S0F0
a/partition:S303030 W1 R8 C3A3A3A Z12
a/swimlane:F565656-484848 S0060A8 W2 C303030 Z12
title:F565656-484848 S3A3A3A W1 R8 H0 CFEFEFE Z20
legend:F303030 S262626 R8
mainframe:F- S262626 W1 R8
m/node:F- S3A3A3A W1 R8 P15 Z12
m/arrow,w/arrow:S303030 W3
w/node:F- S3A3A3A W1 R8 P15
j/node:F303030-262626 S262626 W1 R20 N
j/highlight:F303030-262626 N
g/task:F3A3A3A-262626 S303030 R8 P6 G10 Z12
g/milestone:F484848 S3A3A3A C0060A8 Z12 Yitalic
g/separator:F484848 S484848 Z12 Ybold
g/timeline:F484848 S262626 CFEFEFE Z12
g/closed:FC60 C222
n/network:F3A3A3A-262626 S303030 C3A3A3A
n/group:F- S262626 C484848
e/:F- S262626 Z12
r/:S262626 N''',
  'bluegray': r'''
d10 g10 q5,10 P15 M30 D100 $B5BD00,CF2A2A,EA7400 O10,12
document:F-
*:CFFF NVerdana
component,collections:F33B2E2-009FDB S33B2E2 W1 R8 Z12
rectangle:FFFF-FEFEFE SC2C2C2 W2 R8 C5A5A5A Z12
node,person,action,process:FF5F5F5-F2F2F2 SC2C2C2 W1 C009FDB Z12
database:F33B2E2-009FDB S007FAF W1 Z12
folder:FFFF-F5F5F5 SEA7400 W2 R12 CEA7400 Z12
frame:FFFF-F5F5F5 S0568AE W2 R8 C0568AE Z12
cloud:FF2FCFE-EEE SF2FCFE W1 C009FDB Z12
artifact:FFFF-D2D2D2 SC2C2C2 W1 R8 C5A5A5A Z12
storage:FEE9033-EA7400 SEA7400 W1 Z12
card:F3786BE-0568AE S0568AE W1 R8 Z12
queue:F33B2E2-009FDB S33B2E2 W1 Z12
stack:F33B2E2-009FDB R8 Z12
hexagon,label:F33B2E2-009FDB S33B2E2 W1 R8 C009FDB Z12
agent:FFFA500 S999 W1 R8 C333 Z12
file:FF5F5F5-F2F2F2 S0568AE W1 R8 C5A5A5A Z12
actor,control,entity:F33B2E2-009FDB S33B2E2 W1 C009FDB Z12
boundary:S33B2E2 W1 C009FDB Z12
usecase:F33B2E2-009FDB S33B2E2 W2 Z12
interface:FD95555 SCF2A2A W1 C5A5A5A Z12
package:F- S33B2E2 W2 R12 C009FDB Z12
note:F3786BE-0568AE S0568AE W1 R20 Z12
arrow:S009FDB W3 C5A5A5A Z12
rectangle+:F- S33B2E2 R20
package+,folder+:R30
node+,cloud+,database+,storage+:F- S33B2E2
frame+,card+,q/collections:R20
component+:F- R20
class,object:F33B2E2-009FDB S33B2E2 W1 R20 CD2D2D2 Z11
map,json:F- S007FAF W1 R20 Z12
visibilityicon,j/arrow:S007FAF
class.header:F33B2E2-009FDB
stereotype:CD2D2D2 Z11
spotclass:FF5F5F5 SC2C2C2
spotinterface:FD95555 SA62222
spotenum:FEE9033 SBB5D00
spotabstractclass:FC4CA33 S919700
spotannotation:F3786BE S04538B
state:F33B2E2-009FDB S007FAF W1 R20 CD2D2D2 Z11
s/start:F0568AE S007FAF
s/end:F- S0568AE
s/branch,s/diamond:FF5F5F5-C2C2C2 SC2C2C2 W1
s/fork,s/syncbar:FB5BD00
q/participant:F33B2E2-009FDB S33B2E2 W1 R20 Z12
q/lifeline:SC2C2C2 W1
q/activation:FF5F5F5 S007FAF
q/group:S33B2E2 W1 R20 C5A5A5A Z12
q/groupheader:FF2F2F2 S- W0 C0568AE Z12
q/separator:FFFF-D2D2D2 S959595 R20 C5A5A5A Z12
q/reference:S959595 W1 R20 C5A5A5A
q/referenceheader:F- S- W0 C5A5A5A Z12
q/box:FD2D2D2 S959595 W1 R20 C5A5A5A Z12
q/delay:C5A5A5A Z12
a/activity:F33B2E2-009FDB S009FDB W1 R20
a/diamond:FF5F5F5-C2C2C2 SC2C2C2 C5A5A5A Z12
a/circle:F- S007FAF
a/start:F0568AE
a/end:S0568AE W1
a/activitybar:FB5BD00 SB5BD00
a/partition:S009FDB W1 R20 C009FDB Z12
a/swimlane:FF5F5F5-F2F2F2 S0568AE W2 C009FDB Z12
title:FF5F5F5-F2F2F2 SC2C2C2 W1 R8 H0 C009FDB Z20
legend:FF2F2F2 SC2C2C2 R20 C5A5A5A
mainframe:F- S007FAF W1 R20
m/node:FF5F5F5-F2F2F2 SC2C2C2 W1 R20 P15 C009FDB Z12
m/arrow,w/arrow:S009FDB W3
w/node:FF5F5F5-F2F2F2 SC2C2C2 W1 R20 P15 C009FDB
j/node:F009FDB-007FAF S007FAF W1 R20 N
j/highlight:F009FDB-007FAF N
g/task:F33B2E2-009FDB S009FDB R20 P6 G10 Z12
g/milestone:FF2F2F2 SC2C2C2 C0568AE Z12 Yitalic
g/undone,t/concise:F-
g/separator:FFFF-D2D2D2 S959595 C5A5A5A Z12 Ybold
g/timeline:FF2F2F2 S007FAF C5A5A5A Z12
g/closed:FBB5D00
n/network:F33B2E2-009FDB S009FDB C007FAF
n/server:F33B2E2-009FDB S007FAF W1 R20
n/group:F- S33B2E2 C5A5A5A
t/:S007FAF W1 Z12
e/:F- S007FAF Z12
r/:S007FAF N''',
  'blueprint': r'''
d5 a-5 m-5 w-5 j-5 g5 e-5 r-5 q0,5 P5 M10 O9,17
document:F003153
*:CD9D3D0 NVerdana
component,rectangle,node,database,folder,frame,cloud,artifact,storage,card,queue,hexagon,person,agent,collections,file,actor,control,entity,usecase,interface,action,process,package,label,note,class,object,map,json,state,s/branch,s/diamond,q/participant,q/group,q/groupheader,q/separator,q/reference,q/referenceheader,q/box,a/activity,a/partition,a/swimlane,mainframe,m/node,w/node,j/node,n/server:F003153 SD9D3D0 W1
stack,j/highlight,g/undone,g/closed,t/concise:F003153
boundary,q/lifeline,a/end,w/arrow,t/:SD9D3D0 W1
arrow,visibilityicon,m/arrow,j/arrow,r/:SD9D3D0
spotclass,spotinterface,spotenum,spotabstractclass,spotannotation,s/start,s/end,q/activation,a/start,a/stop,g/milestone,g/separator,g/timeline,n/network,n/group,e/:F003153 SD9D3D0
s/fork,s/syncbar:FD9D3D0
a/activitybar:FD9D3D0 SD9D3D0
title:Z22
legend:F- SD9D3D0
g/task:F003153 SD9D3D0 G5
g/arrow:W1''',
  'carbon-gray': r'''
q0,5 P15 M30 $262626,262626,262626 O10,12
document:F-
*:C262626 NIBM Plex Sans
component,artifact,agent,collections:FF4F4F4 S- W0 R0 Z12
rectangle,frame:FFFF SC6C6C6 W1 R0 Z12
node,database,cloud,storage:FFFF S- W0 Z12
folder,package:FFFF SC6C6C6 W1 Z12
card:FFFF S- W0 R0 Z12
queue,person,file,actor,control,entity:FF4F4F4 S- W0 Z12
stack:FF4F4F4 W0 R0 Z12
hexagon,label:FF4F4F4 S- W0 R0 C000 Z12
boundary:S- W0 Z12
usecase,q/separator:FF4F4F4 SC6C6C6 W1 Z12
interface:FC6C6C6 S- W0 Z12
action,process:F- S- W0 C000 Z12
note:FFFF S262626 W1 Z12
arrow:SC6C6C6 Z12
node+,cloud+,database+,storage+,card+,w/arrow:SC6C6C6 W1
component+:FFFF SC6C6C6 W1
class,object:FF4F4F4 SC6C6C6 W1 R0 Z11
map,json:R0 C000 Z12
class.header,q/activation:FF4F4F4
stereotype:Z11
spotclass:FF4F4F4 SC6C6C6 C000
spotinterface,spotenum:FFFF SFFF
spotabstractclass,a/activitybar:F262626 S262626
spotannotation:FE0E0E0 SC6C6C6
state:FF4F4F4 SC6C6C6 R0 Z11
s/start:F525252-262626
s/end,a/end:S525252-262626
s/branch,s/diamond:FF4F4F4 SF4F4F4
s/fork,s/syncbar:F262626
q/participant,j/node:FF4F4F4 SC6C6C6 R0 Z12
q/actor,q/boundary,q/control,q/entity,q/database,q/collections,q/queue:SC6C6C6 W0.5
q/lifeline,q/reference,m/arrow,j/arrow:SC6C6C6
q/group,q/box:FFFF SC6C6C6 Z12
q/groupheader,q/referenceheader:FF4F4F4 SC6C6C6 Z12
q/delay:Z12
a/activity:FF4F4F4 SC6C6C6 R0
a/diamond:SF4F4F4 Z12
a/circle:FF1F1F1 S181818
a/start:F525252-262626 S222
a/stop:F222 S222
a/partition:FFFF SF4F4F4 Z12 Ybold
a/swimlane:FF4F4F4 SF4F4F4 W1 Z12 Ybold
title:Z20
legend:FFFF S262626 R0
header,footer:C888
caption,n/network,n/server:C000
mainframe:F- C000
m/node:FF4F4F4 SC6C6C6 W1 R0 Z12
w/node:FF4F4F4 SC6C6C6 W1
j/highlight:FC6C6C6 Z12 Yitalic
g/task:FF4F4F4 SC6C6C6 P3 G3 C000 Z12 Ybold
g/milestone:F262626 S262626 Z12 Ybold
g/separator:FF4F4F4 SF4F4F4 Z12 Ybold
g/timeline:F262626 SF4F4F4 CFFF Z12 Ybold NHelvetica
g/arrow:W1
g/closed:FFFD7D9 CFFD7D9
n/group:FFFF SC6C6C6 Ybold
t/:C333 Z12
e/:C000 Z12
r/:C000 N''',
  'cerulean': r'''
d10 g10 q5,10 P15 M40 D100 $73A839,C71C22,DD5600 O10,12
document:F-
*:CFFF NVerdana
component,collections,q/participant:F59B6EC-2FA4E7 S2FA4E7 W1 R8 Z12
rectangle:F- S59B6EC W2 R8 C2FA4E7 Z12
node:FEDF0F2-E9ECEF SE9ECEF W1 C343A40 Z12
database,actor,control,entity:F59B6EC-2FA4E7 S2FA4E7 W1 C343A40 Z12
folder:FFFF-EDF0F2 SDD5600 W2 R12 CDD5600 Z12
frame:FFFF-EDF0F2 S033C73 W2 R8 C033C73 Z12
cloud:FF2FCFE-EEE SF2FCFE W1 C2FA4E7 Z12
artifact:FFFF-F8F9FA SBABDBF W1 R8 C343A40 Z12
storage:FE47833-DD5600 SDD5600 W1 Z12
card,note:F35638F-033C73 S033C73 W1 R8 Z12
queue:F59B6EC-2FA4E7 S2FA4E7 W1 Z12
stack:F59B6EC-2FA4E7 R8 Z12
hexagon,label:F59B6EC-2FA4E7 S2FA4E7 W1 R8 C2FA4E7 Z12
person,action,process:FEDF0F2-E9ECEF SBABDBF W1 C2FA4E7 Z12
agent:FFFA500 S999 W1 R8 C333 Z12
file:FEDF0F2-E9ECEF S033C73 W1 R8 C868E96 Z12
boundary:S2FA4E7 W1 C343A40 Z12
usecase:F59B6EC-2FA4E7 S2FA4E7 W2 Z12
interface:FD2494E SC71C22 W1 C343A40 Z12
package:F- S59B6EC W2 R12 C2FA4E7 Z12
arrow:S2FA4E7 W3 C343A40 Z12
node+,cloud+,database+,storage+,component+:F- S59B6EC
class:F59B6EC-2FA4E7 S2FA4E7 W1 R8 CF8F9FA Z11
object:F59B6EC-2FA4E7 S2FA4E7 W1 R8 C343A40 Z11
map,json:F- S2683B9 W1 R8 Z12
visibilityicon,j/arrow:S2683B9
class.header:F2FA4E7-2683B9
stereotype:CF8F9FA Z11
spotclass:FEDF0F2 SBABDBF
spotinterface:FD2494E S9F161B
spotenum:FE47833 SB14500
spotabstractclass:F8FB961 S5C862E
spotannotation:F35638F S02305C
state:F59B6EC-2FA4E7 S2683B9 W1 R8 C343A40 Z11
s/start:F033C73 S2683B9
s/end:F- S033C73
s/branch,s/diamond:FFFF-EDF0F2 SBABDBF W1
s/fork,s/syncbar:F73A839
q/lifeline:SBABDBF W1
q/activation:FEDF0F2 S2683B9
q/group:S59B6EC W1 R8 C343A40 Z12
q/groupheader:FE9ECEF S- W0 C033C73 Z12
q/separator:FFFF-F8F9FA S868E96 R8 C343A40 Z12
q/reference:S868E96 W1 R8 C343A40
q/referenceheader:F- S- W0 C343A40 Z12
q/box:FF8F9FA S868E96 W1 R8 C343A40 Z12
q/delay:C343A40 Z12
a/activity:F59B6EC-2FA4E7 S2FA4E7 W1 R8
a/diamond:FFFF-EDF0F2 SBABDBF C343A40 Z12
a/circle:F- S2683B9
a/start:F033C73
a/end:S033C73 W1
a/activitybar:F73A839 S73A839
a/partition:S2FA4E7 W1 R8 C2FA4E7 Z12
a/swimlane:FEDF0F2-E9ECEF S033C73 W2 C2FA4E7 Z12
title:FEDF0F2-E9ECEF SBABDBF W1 R8 H0 C2FA4E7 Z20
legend:FE9ECEF SBABDBF R8 C343A40
mainframe:F- S2683B9 W1 R8
m/node:FEDF0F2-E9ECEF SE9ECEF W1 R8 P15 C343A40 Z12
m/arrow,w/arrow:S2FA4E7 W3
w/node:FEDF0F2-E9ECEF SE9ECEF W1 R8 P15 C343A40
j/node:F2FA4E7-2683B9 S2683B9 W1 R20 N
j/highlight:F2FA4E7-2683B9 N
g/task:F59B6EC-2FA4E7 S2FA4E7 R8 P6 G10 Z12
g/milestone:FE9ECEF SBABDBF C033C73 Z12 Yitalic
g/undone,t/concise:F-
g/separator:FFFF-F8F9FA S868E96 C343A40 Z12 Ybold
g/timeline:FE9ECEF S2683B9 C343A40 Z12
g/closed:FB14500
n/network:F59B6EC-2FA4E7 S2FA4E7 C2683B9
n/server:F59B6EC-2FA4E7 S2683B9 W1 R8
n/group:F- S59B6EC C343A40
t/:S2683B9 W1 Z12
e/:F- S2683B9 Z12
r/:S2683B9 N''',
  'cerulean-outline': r'''
d10 g10 q5,10 P15 M40 D100 $73A839,C71C22,DD5600 O10,12
document:F-
*:C2FA4E7 NVerdana
component,hexagon,collections,label,q/participant:F- S2FA4E7 W1 R8 Z12
rectangle:F- S2FA4E7 W2 R8 Z12
node:F- S343A40 W1 C343A40 Z12
database,queue,actor,control,entity:F- S2FA4E7 W1 Z12
folder:F- SDD5600 W2 R12 CDD5600 Z12
frame:F- S033C73 W2 R8 C033C73 Z12
cloud:FF2FCFE-EEE SF2FCFE W1 C343A40 Z12
artifact,file:F- S868E96 W1 R8 C868E96 Z12
storage:F- SDD5600 W1 CDD5600 Z12
card,note:F- S033C73 W1 R8 C033C73 Z12
stack:F- R8 Z12
person,action,process:F- SBABDBF W1 Z12
agent:F- S999 W1 R8 C333 Z12
boundary:S2FA4E7 W1 Z12
usecase:F- S2FA4E7 W2 Z12
interface:F- SC71C22 W1 C343A40 Z12
package:F- S2FA4E7 W2 R12 Z12
arrow:S2FA4E7 W3 C343A40 Z12
node+,storage+:S2FA4E7
cloud+:F- S2FA4E7
class:F- S2FA4E7 W1 R8 C343A40 Z11
object,state:F- S2FA4E7 W1 R8 CBABDBF Z11
map,json:F- S2683B9 W1 R8 Z12
visibilityicon,a/circle,j/arrow:S2683B9
class.header:F2FA4E7-2683B9
stereotype:C343A40 Z11
spotclass:FEDF0F2 SBABDBF
spotinterface:FD2494E SFFF
spotenum:FE47833 SFFF
spotabstractclass:F8FB961 SFFF
spotannotation:F35638F SFFF
s/start:F033C73 S2683B9
s/end:F- S033C73
s/branch,s/diamond:F- SBABDBF W1
s/fork,s/syncbar:F73A839
q/lifeline:SBABDBF W1
q/activation:F- S2683B9
q/group:S2FA4E7 W1 R8 C343A40 Z12
q/groupheader:FE9ECEF S- W0 C033C73 Z12
q/separator:FF8F9FA S868E96 R8 C343A40 Z12
q/reference:S868E96 W1 R8 C343A40
q/referenceheader:F- S- W0 C343A40 Z12
q/box:F- S868E96 W1 R8 C343A40 Z12
q/delay:C343A40 Z12
a/activity:F- S2FA4E7 W1 R8
a/diamond:SBABDBF CBABDBF Z12
a/start:F033C73
a/stop,g/undone,t/concise:F-
a/end:S033C73 W1
a/activitybar:F73A839 S73A839
a/partition:S2FA4E7 W1 R8 Z12
a/swimlane:FEDF0F2-E9ECEF S033C73 W2 Z12
title:F- SBABDBF W1 R8 H0 Z20
legend:F- SBABDBF R8 C343A40
mainframe,n/server:F- S2683B9 W1 R8
m/node:F- S343A40 W1 R8 P15 C343A40 Z12
m/arrow,w/arrow:S2FA4E7 W3
w/node:F- S343A40 W1 R8 P15 C343A40
j/node:F- S2683B9 W1 R20 N
j/highlight:F- N
g/task:F- S2FA4E7 R8 P6 G10 Z12
g/milestone:FE9ECEF SBABDBF C033C73 Z12 Yitalic
g/separator:FF8F9FA S868E96 C343A40 Z12 Ybold
g/timeline:FE9ECEF S2683B9 CBABDBF Z12
g/closed:FFFF CDD5600
n/network:F- S2FA4E7 C2683B9
n/group:F- S2FA4E7 C343A40
t/:S2683B9 W1 Z12
e/:F- S2683B9 Z12
r/:S2683B9 N''',
  'cloudscape-design': r'''
q0,5 P15 M40 D100 $037F0C,D91515,ECDD00 O10,12
document:F-
*:C000716 NVerdana
component,collections:F1388F5-0972D3 S0972D3 W1 R8 CD1D5DB Z12
rectangle:F- S000716 W2 R8 Z12
node:F- SD1D5DB W1 CD1D5DB Z12
database,actor,control,entity:F1388F5-0972D3 S0972D3 W1 Z12
folder:FEEE SECDD00 W2 R12 CECDD00 Z12
frame:FEEE S0972D3 W2 R8 C0972D3 Z12
cloud:F- S000716 W1 Z12
artifact:F000716 S000612 W1 R8 CD1D5DB Z12
storage:FECDD00 SBDB100 W1 C868E96 Z12
card:F0972D3 S075BA9 W1 R8 CFFF Z12
queue:F1388F5-0972D3 S0972D3 W1 CD1D5DB Z12
stack:F1388F5-0972D3 R8 CD1D5DB Z12
hexagon,label:F1388F5-0972D3 S0972D3 W1 R8 C000 Z12
person,action,process:FFFF-EEE SEEE W1 C000 Z12
agent:FECDD00 SFFF11C W1 R8 C868E96 Z12
file:FEEE SD1D5DB W1 R8 Z12
boundary:S0972D3 W1 Z12
usecase:F1388F5-0972D3 S0972D3 W2 CD1D5DB Z12
interface:FAE1111 SD91515 W1 Z12
package:F- S000716 W2 R12 Z12
note:F0972D3 S- W0 R8 CFFF Z12
arrow:SA4AAB0 W2 Z12
node+:S000716
database+,storage+,component+:F- S000716
class,object:F1388F5-0972D3 S0972D3 W1 R8 CD1D5DB Z11
map,q/participant:F1388F5-0972D3 S0972D3 R8 CD1D5DB Z12
json:R8 C000 Z12
class.header:F1388F5-0972D3
stereotype:CD1D5DB Z11
spotclass:FFFF SBEBEBE C000
spotinterface:FEB3232 SAE1111
spotenum:FFFF11C SBDB100
spotabstractclass:F04980E S02660A
spotannotation:F1388F5 S075BA9
state:F1388F5-0972D3 S0972D3 R8 Z11
s/start:F0972D3
s/end,q/lifeline,a/end:S0972D3
s/branch,s/diamond:FEEE SBEBEBE
s/fork,s/syncbar:F037F0C
q/actor,q/boundary,q/control,q/entity,q/database,q/collections,q/queue:W0.5
q/activation:FEEE
q/group:FFFF S000716 W1 R8 Z12
q/groupheader:FEEE@0.502 S000716 C0972D3 Z12
q/separator:SFFF R8 Z12
q/reference:FFFF SEEE R8
q/referenceheader:FEEE@0.502 SEEE Z12
q/box:FFFF S6A727A R8 C6A727A Z12
q/delay:CD1D5DB Z12
a/activity:F1388F5-0972D3 S0972D3 R8 CD1D5DB
a/diamond:FEEE SBEBEBE C000716 Z12
a/circle:FF1F1F1 S181818
a/start:F0972D3 S222
a/stop:F222 S222
a/activitybar:F037F0C S037F0C
a/partition:S0972D3 R8 C0972D3 Z12
a/swimlane:FFFF-EEE S0972D3 W2 C0972D3 Z12
title:FFFF-EEE SEEE W1 R8 H0 C0972D3 Z20
legend:F- SBEBEBE R8
header,footer:C888
caption:C000
mainframe:F- R8 C000
m/node:F1388F5-0972D3 S075BA9 W1 R20 P15 CD1D5DB Z12
m/arrow:S075BA9
w/node:F1388F5-0972D3 S075BA9 W1 R20 P15 CD1D5DB
w/arrow,g/note:S075BA9 W1
j/node,j/highlight,r/:C000 N
g/task:F1388F5-0972D3 SFFF R8 P6 G10 CD1D5DB Z12
g/milestone:FFFF SBEBEBE C0972D3 Z16 Yitalic
g/separator:FFFF-EEE SEEE Z12
g/timeline:FEEE Z12
g/closed:FBDB100 CFFF
n/network:F1388F5-0972D3 SFFF C075BA9
n/server:F1388F5-0972D3 R8 CD1D5DB
n/group:FFFF SA1A9B5
t/:C333 Z12
e/:C000 Z12''',
  'crt-amber': r'''
d5 a-5 m-5 w-5 j-5 g5 e-5 r-5 q0,5 P5 M10 O9,17
document:F282828
*:CFFB000 NVerdana
component,rectangle,node,database,folder,frame,cloud,artifact,storage,card,queue,hexagon,person,agent,collections,file,actor,control,entity,usecase,interface,action,process,package,label,note,class,object,map,json,state,s/branch,s/diamond,q/participant,q/group,q/reference,a/activity,a/partition,a/swimlane,mainframe,m/node,w/node,j/node,n/server:F282828 SFFB000 W1
stack,j/highlight,g/undone,g/closed,t/concise:F282828
boundary,q/lifeline,a/end,w/arrow,t/:SFFB000 W1
arrow,visibilityicon,m/arrow,j/arrow,r/:SFFB000
spotclass,spotinterface,spotenum,spotabstractclass,spotannotation,a/activitybar:FFFB000 SFFB000
s/start,s/end,q/activation,a/start,a/stop,g/milestone,g/timeline,n/network,n/group,e/:F282828 SFFB000
s/fork,s/syncbar:FFFB000
q/groupheader,q/referenceheader:FFFB000 S- W0 C282828
q/separator:FFFB000 SFFB000 W1 C282828
q/box:F282828 SFFB000 W3
title:Z22
legend:F- SFFB000
g/task:F282828 SFFB000 G5
g/separator:FFFB000 SFFB000 C282828 Ybold
g/arrow:W1''',
  'crt-green': r'''
d5 a-5 m-5 w-5 j-5 g5 e-5 r-5 q0,5 P5 M10 O9,17
document:F282828
*:C3F3 NVerdana
component,rectangle,node,database,folder,frame,cloud,artifact,storage,card,queue,hexagon,person,agent,collections,file,actor,control,entity,usecase,interface,action,process,package,label,note,class,object,map,json,state,s/branch,s/diamond,q/participant,q/group,q/reference,a/activity,a/partition,a/swimlane,mainframe,m/node,w/node,j/node,n/server:F282828 S3F3 W1
stack,j/highlight,g/undone,g/closed,t/concise:F282828
boundary,q/lifeline,a/end,w/arrow,t/:S3F3 W1
arrow,visibilityicon,m/arrow,j/arrow,r/:S3F3
spotclass,spotinterface,spotenum,spotabstractclass,spotannotation,a/activitybar:F3F3 S3F3
s/start,s/end,q/activation,a/start,a/stop,g/milestone,g/timeline,n/network,n/group,e/:F282828 S3F3
s/fork,s/syncbar:F3F3
q/groupheader,q/referenceheader:F3F3 S- W0 C282828
q/separator:F3F3 S3F3 W1 C282828
q/box:F282828 S3F3 W3
title:Z22
legend:F- S3F3
g/task:F282828 S3F3 G5
g/separator:F3F3 S3F3 C282828 Ybold
g/arrow:W1''',
  'cyborg': r'''
d10 g10 q5,10 P15 M40 D100 $77B300,C00,F80 O10,12
document:F-
*:CFFF NVerdana
component,collections,q/participant:F2A9FD6 S55B2DE W1 R8 Z12
rectangle:F444 S55B2DE W2 R8 Z12
node:F555 SADAFAE W1 CADAFAE Z12
database,actor,control,entity:F2A9FD6 S55B2DE W1 CADAFAE Z12
folder:F444 SF80 W2 R12 CF80 Z12
frame:F444 S93C W2 R8 C93C Z12
cloud:F222-000 S222 W1 CADAFAE Z12
artifact:FADAFAE SBDBFBE W1 R8 C222 Z12
storage:FF80 SFFA033 W1 Z12
card,note:F93C SAD5CD6 W1 R8 Z12
queue:F2A9FD6 S55B2DE W1 Z12
stack:F2A9FD6 R8 Z12
hexagon,label:F2A9FD6 S55B2DE W1 R8 C2A9FD6 Z12
person,action,process:F444-555 S777 W1 C2A9FD6 Z12
agent:FF80 SCC6D00 W1 R8 CADAFAE Z12
file:F777 SADAFAE W1 R8 CADAFAE Z12
boundary:S55B2DE W1 CADAFAE Z12
usecase:F2A9FD6 S55B2DE W2 Z12
interface:FD63333 SC00 W1 CADAFAE Z12
package:F555 S2A9FD6 W2 R12 C2A9FD6 Z12
arrow:S2A9FD6 W3 Z12
rectangle+,cloud+,database+,storage+,component+:F555 S2A9FD6
node+:S2A9FD6
class:F2A9FD6 S55B2DE W1 R8 C222 Z11
object,state:F2A9FD6 S55B2DE W1 R8 Z11
map,json:F- S55B2DE W1 R8 Z12
visibilityicon,a/stop,j/arrow:S55B2DE
class.header:F227FAB
stereotype:C222 Z11
spotclass:F777 S444
spotinterface:FA30000 SD63333
spotenum:FCC6D00 SFFA033
spotabstractclass:F5F8F00 S92C233
spotannotation:F9F161B SAD5CD6
s/start,a/start:F93C S55B2DE
s/end:F- S93C
s/branch,s/diamond:F444 S777 W1
s/fork,s/syncbar:F77B300
q/lifeline:S555 W1
q/activation:F777 S55B2DE
q/group:F555 S2A9FD6 W1 R8 CADAFAE Z12
q/groupheader:F555 S- W0 C93C Z12
q/separator:FADAFAE SADAFAE R8 C222 Z12
q/reference:S555 W1 R8
q/referenceheader:F555 S- W0 Z12
q/box:F- SADAFAE W1 R8 CADAFAE Z12
q/delay:CADAFAE Z12
a/activity,n/server:F2A9FD6 S55B2DE W1 R8
a/diamond:F444 S777 Z12
a/circle,g/undone,t/concise:F-
a/end:S93C W1
a/activitybar:F77B300 S77B300
a/partition:S2A9FD6 W1 R8 C2A9FD6 Z12
a/swimlane:F444-555 S93C W2 C2A9FD6 Z12
title:F444-555 S777 W1 R8 H0 C2A9FD6 Z20
legend:F555 S777 R8 CADAFAE
mainframe:F- S55B2DE W1 R8
m/node:F555 SADAFAE W1 R8 P15 CADAFAE Z12
m/arrow,w/arrow:S2A9FD6 W3
w/node:F555 SADAFAE W1 R8 P15 CADAFAE
j/node:F2A9FD6-55B2DE S55B2DE W1 R20 N
j/highlight:F2A9FD6-55B2DE N
g/task:F2A9FD6 S2A9FD6 R8 P6 G10 Z12
g/milestone:F555 S777 C93C Z12 Yitalic
g/separator:FADAFAE SADAFAE C222 Z12 Ybold
g/timeline:F555 S55B2DE Z12
g/closed:FFFA033
n/network:F2A9FD6 S2A9FD6 C227FAB
n/group:F555 S2A9FD6 CADAFAE
t/:S55B2DE W1 Z12
e/:F- S55B2DE Z12
r/:S55B2DE N''',
  'cyborg-outline': r'''
d10 g10 q5,10 P15 M40 D100 $77B300,C00,F80 O10,12
document:F-
*:C2A9FD6 NVerdana
component,hexagon,collections,label,map,json,q/participant:F- S55B2DE W1 R8 Z12
rectangle:F- S55B2DE W2 R8 Z12
node:F- SADAFAE W1 CADAFAE Z12
database,queue,actor,control,entity:F- S55B2DE W1 Z12
folder:F- SF80 W2 R12 CF80 Z12
frame:F- S93C W2 R8 C93C Z12
cloud:F- SF2FCFE W1 CADAFAE Z12
artifact:F- SBDBFBE W1 R8 CBDBFBE Z12
storage:F- SFFA033 W1 CF80 Z12
card:F- S93C W1 R8 C93C Z12
stack:F- R8 Z12
person,action,process:F- S777 W1 Z12
agent:F- SCC6D00 W1 R8 CADAFAE Z12
file:F- S555 W1 R8 C555 Z12
boundary,t/:S55B2DE W1 Z12
usecase:F- S55B2DE W2 Z12
interface:F- SC00 W1 CADAFAE Z12
package:F- S2A9FD6 W2 R12 Z12
note:F- SAD5CD6 W1 R8 CAD5CD6 Z12
arrow:S2A9FD6 W3 CFFF Z12
rectangle+,node+,cloud+,database+,storage+,component+:S2A9FD6
class:F- S55B2DE W1 R8 CADAFAE Z11
object,state:F- S55B2DE W1 R8 C777 Z11
visibilityicon,j/arrow:S55B2DE
class.header:F227FAB
stereotype:CADAFAE Z11
spotclass:F777 S444
spotinterface:FA30000 SD63333
spotenum:FCC6D00 SFFA033
spotabstractclass:F5F8F00 S92C233
spotannotation:F7A29A3 SAD5CD6
s/start,a/start:F93C S55B2DE
s/end:F- S93C
s/branch,s/diamond:F- S777 W1
s/fork,s/syncbar:F77B300
q/lifeline:S555 W1
q/activation,a/stop:F- S55B2DE
q/group:S2A9FD6 W1 R8 CADAFAE Z12
q/groupheader:F- S- W0 C93C Z12
q/separator:F- SADAFAE R8 CADAFAE Z12
q/reference:SADAFAE W1 R8 CADAFAE
q/referenceheader:F- S- W0 CADAFAE Z12
q/box:F- SADAFAE W1 R8 CADAFAE Z12
q/delay:CADAFAE Z12
a/activity,mainframe,n/server:F- S55B2DE W1 R8
a/diamond:S777 C777 Z12
a/end:S93C W1
a/activitybar:F77B300 S77B300
a/partition:S2A9FD6 W1 R8 Z12
a/swimlane:F444-555 S93C W2 Z12
title:F- S777 W1 R8 H0 Z20
legend:F- S777 R8 CADAFAE
m/node:F- SADAFAE W1 R8 P15 CADAFAE Z12
m/arrow,w/arrow:S2A9FD6 W3
w/node:F- SADAFAE W1 R8 P15 CADAFAE
j/node:F- S55B2DE W1 R20 N
j/highlight:F- N
g/task:F- S2A9FD6 R8 P6 G10 Z12
g/milestone:F555 S777 C93C Z12 Yitalic
g/undone,t/concise:F-
g/separator:SADAFAE CADAFAE Z12 Ybold
g/timeline:F555 S55B2DE C777 Z12
g/closed:FFFA033 CF80
n/network:F- S2A9FD6 C227FAB
n/group:F- S2A9FD6 CADAFAE
e/:F- S55B2DE Z12
r/:S55B2DE N''',
  'hacker': r'''
d10 g10 q5,10 P15 M40 D100 $90A959,AC4142,F4BF75 O10,12
document:F-
*:C151515 NVerdana
component,collections:FD3F198-B5E853 SD3F198 W1 R8 Z12
rectangle:F- SB5E853 W2 R8 C6D8B32 Z12
node,database:F151515-000 SD3F198 W1 CEAEAEA Z12
folder:F151515-000 SF4BF75 W2 R12 CF4BF75 Z12
frame:F151515-000 SAA759F W2 R8 CAA759F Z12
cloud:F- SEAEAEA W1 CEAEAEA Z12
artifact:FEAEAEA SFFF W1 R8 Z12
storage:FF6CC91-F4BF75 SF6CC91 W1 Z12
card:FBB91B2-AA759F SBB91B2 W1 R8 CFFF Z12
queue:FD3F198-B5E853 SD3F198 W1 Z12
stack:FD3F198-B5E853 R8 Z12
hexagon,label:FD3F198-B5E853 SD3F198 W1 R8 CB5E853 Z12
person,action,process:F151515-000 SB5E853 W1 CB5E853 Z12
agent:FF6CC91-F4BF75 SF6CC91 W1 R8 CEAEAEA Z12
file:F88B2C4-6A9FB5 S88B2C4 W1 R8 CEAEAEA Z12
actor,control,entity:FD3F198-B5E853 SD3F198 W1 CEAEAEA Z12
boundary:SD3F198 W1 CEAEAEA Z12
usecase:FD3F198-B5E853 SD3F198 W2 Z12
interface:FBD6768-AC4142 SBD6768 W1 CEAEAEA Z12
package:F151515 SB5E853 W2 R12 CB5E853 Z12
note:FBB91B2-885E7F S885E7F W1 R40 CFFF Z12
arrow:SB5E853 W3 CFFF Z12
rectangle+:F151515 R40
package+,folder+:R60
node+,cloud+,database+,storage+:F151515 SB5E853
frame+,card+,q/collections:R40
component+:F151515 SB5E853 R40
class,object:FD3F198-B5E853 SD3F198 W1 R40 Z11
map,json:F- S6D8B32 W1 R40 Z12
visibilityicon,j/arrow:S6D8B32
class.header:FD3F198-B5E853
stereotype:Z11
spotclass:F557F91 S88B2C4
spotinterface:FBD6768 SFFF
spotenum:FF6CC91 SFFF
spotabstractclass:FA6BA7A SFFF
spotannotation:FBB91B2 S885E7F
state:FD3F198-B5E853 SD3F198 W1 R40 CFEFEFE Z11
s/start:FAA759F S6D8B32
s/end:F- SAA759F
s/branch,s/diamond:F88B2C4-6A9FB5 S88B2C4 W1
s/fork,s/syncbar:F90A959
q/participant:FD3F198-B5E853 SD3F198 W2 R40 Z12
q/lifeline:S6A9FB5 W1
q/activation:F557F91 S6D8B32
q/group:F151515 SB5E853 W1 R40 CEAEAEA Z12
q/groupheader:F151515 S- W0 CAA759F Z12
q/separator:FEAEAEA SEAEAEA R40 Z12
q/reference:SEAEAEA W1 R40 CEAEAEA
q/referenceheader:F151515 S- W0 CEAEAEA Z12
q/box:F- SEAEAEA W1 R40 CEAEAEA Z12
q/delay:CEAEAEA Z12
a/activity:FD3F198-B5E853 SD3F198 W1 R40
a/diamond:F88B2C4-6A9FB5 S88B2C4 CFEFEFE Z12
a/circle:F- S6D8B32
a/start:FAA759F
a/end:SAA759F W1
a/activitybar:F90A959 S90A959
a/partition:F151515-000 SB5E853 W1 R40 CB5E853 Z12
a/swimlane:F88B2C4-6A9FB5 SAA759F W2 CB5E853 Z12
title:F151515-000 SB5E853 W1 R8 H0 CB5E853 Z20
legend:F6A9FB5 S557F91 R40 CEAEAEA
mainframe:F- S6D8B32 W1 R40
m/node:FD3F198-B5E853 SD3F198 W1 R40 P5 Ybold
m/rootnode,w/rootnode:P15 C6A9FB5 Z16
m/leafnode,w/leafnode:P4 Z12 Yplain
m/arrow,w/arrow:SB5E853 W3
w/node:FD3F198-B5E853 SD3F198 W1 R40 P5 Z14 Ybold
j/node:FB5E853-6D8B32 S6D8B32 W1 R20 N
j/highlight:FB5E853-6D8B32 N
g/task:FD3F198-B5E853 SB5E853 R40 P6 G10 Z12
g/milestone:F6A9FB5 S557F91 CAA759F Z12 Yitalic
g/undone,t/concise:F-
g/separator:FEAEAEA SEAEAEA Z12 Ybold
g/timeline:F6A9FB5 S6D8B32 CFEFEFE Z12
g/closed:FFFF
n/network:FD3F198-B5E853 SB5E853 CD3F198
n/server:FD3F198-B5E853 S6D8B32 W1 R40
n/group:F151515 SB5E853 CEAEAEA
t/:S6D8B32 W1 Z12
e/:F- S6D8B32 Z12
r/:S6D8B32 N''',
  'lightgray': r'''
d10 g10 q5,10 P15 M30 D100 $393,F33,FFAE42 O10,12
document:F-
*:C369 NVerdana
component,collections:FF3F3F3-E2E2E2 SF3F3F3 W1 R8 Z12
rectangle:F- SF3F3F3 W2 R8 Z12
node,database:F- SF3F3F3 W1 Z12
folder:FF3F3F3 SFFAE42 W2 R12 CFFAE42 Z12
frame:FF3F3F3 S369 W2 R8 Z12
cloud:FF2FCFE-EEE SFFF W1 Z12
artifact:FFFF-FCFCFC SA8A8A8 W1 R8 CA8A8A8 Z12
storage:FFFBE68-FFAE42 SFFAE42 W1 CFFF Z12
card:F5C85AD-369 S369 W1 R8 CFFF Z12
queue,actor,control,entity:FF3F3F3-E2E2E2 SF3F3F3 W1 Z12
stack:FF3F3F3-E2E2E2 R8 Z12
hexagon,label:FF3F3F3-E2E2E2 SF3F3F3 W1 R8 CE2E2E2 Z12
person,action,process:FDBDBDB-D2D2D2 SD2D2D2 W1 CE2E2E2 Z12
agent:FFFA500 S999 W1 R8 C333 Z12
file:FDBDBDB-D2D2D2 SA8A8A8 W1 R8 CFFF Z12
boundary:SF3F3F3 W1 Z12
usecase:FF3F3F3-E2E2E2 SF3F3F3 W2 Z12
interface:FFF5C5C SF33 W1 C303030 Z12
package:F- SF3F3F3 W2 R12 Z12
note:F5C85AD-369 S369 W1 R15 CFFF Z12
arrow:SE2E2E2 W3 C303030 Z12
rectangle+,frame+,card+,q/collections:R15
package+,folder+:R22.5
cloud+,storage+:F- SF3F3F3
component+:F- R15
class,object:FF3F3F3-E2E2E2 SF3F3F3 W1 R15 C303030 Z11
map,json:F- S888 W1 R15 Z12
visibilityicon,j/arrow:S888
class.header:FF3F3F3-888
stereotype:C303030 Z11
spotclass:FDBDBDB SA8A8A8
spotinterface:FFF5C5C SCC2929
spotenum:FFFBE68 SCC8B35
spotabstractclass:F5CAD5C S297A29
spotannotation:F5C85AD S29527A
state:FF3F3F3-E2E2E2 S888 W1 R15 CFFF Z11
s/start:F369 S888
s/end:F- S369
s/branch,s/diamond:FD2D2D2-A8A8A8 SA8A8A8 W1
s/fork,s/syncbar:F393
q/participant:FF3F3F3-E2E2E2 SF3F3F3 W1 R15 Z12
q/lifeline:SA8A8A8 W1
q/activation:FDBDBDB S888
q/group:SF3F3F3 W1 R15 C303030 Z12
q/groupheader:FD2D2D2 S- W0 Z12
q/separator:FFFF-FCFCFC S737373 R15 C303030 Z12
q/reference:S737373 W1 R15 C303030
q/referenceheader:F- S- W0 C303030 Z12
q/box:FFCFCFC S737373 W1 R15 C303030 Z12
q/delay:C303030 Z12
a/activity:FF3F3F3-E2E2E2 SF3F3F3 W1 R15
a/diamond:FD2D2D2-A8A8A8 SA8A8A8 CFFF Z12
a/circle:F- S888
a/start:F369
a/end:S369 W1
a/activitybar:F393 S393
a/partition:SE2E2E2 W1 R15 C888 Z12
a/swimlane:FDBDBDB-D2D2D2 S369 W2 CE2E2E2 Z12
title:FDBDBDB-D2D2D2 SD2D2D2 W1 R8 H0 CFFF Z20
legend:FE2E2E2 S888
mainframe:F- S888 W1 R15
m/node:F- SF3F3F3 W1 R15 P15 Z12
m/arrow,w/arrow:SE2E2E2 W3
w/node:F- SF3F3F3 W1 R15 P15
j/node:FE2E2E2-888 S888 W1 R20 N
j/highlight:FE2E2E2-888 N
g/task:FF3F3F3-E2E2E2 SE2E2E2 R15 P6 G10 Z12
g/milestone:FD2D2D2 SA8A8A8 Z12 Yitalic
g/undone,t/concise:F-
g/separator:FFFF-FCFCFC S737373 C303030 Z12 Ybold
g/timeline:FD2D2D2 S888 CFFF Z12
g/closed:FCC8B35 CFFF
n/network:FF3F3F3-E2E2E2 SE2E2E2 C888
n/server:FF3F3F3-E2E2E2 S888 W1 R15
n/group:F- SF3F3F3 C303030
t/:S888 W1 Z12
e/:F- S888 Z12
r/:S888 N''',
  'mars': r'''

document:FF9F9F9
component,rectangle,frame,artifact,card,stack,hexagon,agent,file,label,class,object,map,json,state,q/reference,q/box,a/activity,a/partition,m/node,w/node,g/task,n/server:R7
database:FA4DBD8 S191919 C191919
folder,package:R10.5
queue:FE55756 S191919 W1.5 CFFF
collections:FE55756 S191919 W1.5 R7 C191919
actor:F191919 S191919 C191919
boundary,g/separator:S191919 C191919
control,entity:FEFBABC S191919 C191919
note:FE5E5E5 S191919 W1.5 R7 C191919
arrow,m/arrow,w/arrow:S191919
rectangle+,node+,frame+,cloud+,storage+,card+,component+,q/lifeline:S393939
package+,folder+:S393939 W1
q/participant:FE55756 S191919 W1.5 R7 CF9F9F9
q/group:S393939 W1 R7 C393939
q/groupheader:S393939 C191919
q/separator:S191919 W1 R7 C191919
legend:F- R7
mainframe:FF9F9F9 R7
n/group:S393939 C393939''',
  'materia': r'''
d10 g10 q5,10 P15 M40 D100 $4CAF50,E51C23,FF9800 O10,12
document:F-
*:CFFF NVerdana
component,collections,q/participant:F4DABF5-2196F3 S2196F3 W1 R8 H4 Z12
rectangle:FFFF SCCC W2 R8 H4 C2196F3 Z12
node:FFFF S222 W1 H4 C222 Z12
database,actor,control,entity:F4DABF5-2196F3 S2196F3 W1 H4 C222 Z12
folder:FFFF SFF9800 W2 R12 H4 CFF9800 Z12
frame:FFFF S9C27B0 W2 R8 H4 C9C27B0 Z12
cloud:FF2FCFE-EEE SF2FCFE W1 H4 C222 Z12
artifact,file:FFFF S666 W1 R8 H4 C666 Z12
storage:FFFAD33-FF9800 SFF9800 W1 H4 Z12
card,note:FB052C0-9C27B0 S9C27B0 W1 R8 H4 Z12
queue:F4DABF5-2196F3 S2196F3 W1 H4 Z12
stack:F4DABF5-2196F3 R8 Z12
hexagon,label:F4DABF5-2196F3 S2196F3 W1 R8 H4 C2196F3 Z12
person:FFFF SCCC W1 H4 C2196F3 Z12
agent:FFFA500 S999 W1 R8 H4 C333 Z12
boundary:S2196F3 W1 H4 C222 Z12
usecase:F4DABF5-2196F3 S2196F3 W2 Z12
interface:FB7161C SE51C23 W1 H4 C222 Z12
action,process:FFFF SCCC W1 C2196F3 Z12
package:FFFF S2196F3 W2 R12 H4 Z12
arrow:S2196F3 W3 C222 Z12
rectangle+,node+:S2196F3
cloud+,storage+:FFFF S2196F3
database+,component+:FFFF
class:F4DABF5-2196F3 S2196F3 W1 R8 H4 Z11
object:F4DABF5-2196F3 S2196F3 W1 R8 H4 C222 Z11
map,json:F- S1A78C2 W1 R8 H4 Z12
visibilityicon,j/arrow:S1A78C2
class.header:F2196F3-1A78C2
stereotype:Z11
spotclass:FFFF SCCC
spotinterface:FB7161C SB7161C
spotenum:FFFAD33 SCC7A00
spotabstractclass:F70BF73 S3D8C40
spotannotation:FB052C0 S7D1F8D
state:F- S1A78C2 W1 R8 H4 C222 Z11
s/start:F9C27B0 S1A78C2 H4
s/end:F- S9C27B0
s/branch,s/diamond:FFFF SCCC W1 H4
s/fork,s/syncbar:F4CAF50 H4
q/lifeline:SCCC W1
q/activation:S1A78C2 H4
q/group:FFFF S2196F3 W1 R8 C222 Z12
q/groupheader:FFFF S- W0 C9C27B0 Z12
q/separator:FFFF S666 R8 H4 C222 Z12
q/reference:S666 W1 R8 H4 C222
q/referenceheader:F- S- W0 C222 Z12
q/box:FFFF S666 W1 R8 C222 Z12
q/delay:C222 Z12
a/activity:F4DABF5-2196F3 S2196F3 W1 R8 H4
a/diamond:FFFF SCCC C222 Z12
a/circle:F- S1A78C2
a/start:F9C27B0 H4
a/stop:H4
a/end:S9C27B0 W1 H4
a/activitybar:F4CAF50 S4CAF50 H4
a/partition:S2196F3 W1 R8 H4 C2196F3 Z12
a/swimlane:FFFF S9C27B0 W2 C2196F3 Z12
title:FFFF SCCC W1 R8 H0 C2196F3 Z20
legend:FFFF SCCC R8 C222
mainframe:F- S1A78C2 W1 R8 H4
m/node:FFFF S222 W1 R8 H4 P15 C222 Z12
m/arrow,w/arrow:S2196F3 W3
w/node:FFFF S222 W1 R8 H4 P15 C222
j/node:F2196F3-1A78C2 S1A78C2 W1 R20 N
j/highlight:F2196F3-1A78C2 N
g/task:F4DABF5-2196F3 S2196F3 R8 P6 G10 Z12
g/milestone:FFFF SCCC C9C27B0 Z12 Yitalic
g/undone,t/concise:F-
g/separator:FFFF S666 C222 Z12 Ybold
g/timeline:FFFF S1A78C2 C222 Z12
g/closed:FCC7A00
n/network:F4DABF5-2196F3 S2196F3 H4 C1A78C2
n/server:F4DABF5-2196F3 S1A78C2 W1 R8 H4
n/group:FFFF S2196F3 C222
t/:S1A78C2 W1 Z12
e/:F- S1A78C2 Z12
r/:S1A78C2 N''',
  'materia-outline': r'''
d10 g10 q5,10 P15 M40 D100 $4CAF50,E51C23,FF9800 O10,12
document:F-
*:C2196F3 NVerdana
component,hexagon,collections,label,q/participant:F- S2196F3 W1 R8 H4 Z12
rectangle:F- S2196F3 W2 R8 H4 Z12
node:F- S222 W1 H4 C222 Z12
database,queue,actor,control,entity:F- S2196F3 W1 H4 Z12
folder:F- SFF9800 W2 R12 H4 CFF9800 Z12
frame:F- S9C27B0 W2 R8 H4 C9C27B0 Z12
cloud:FF2FCFE-EEE SF2FCFE W1 H4 C222 Z12
artifact,file:F- S666 W1 R8 H4 C666 Z12
storage:F- SFF9800 W1 H4 CFF9800 Z12
card,note:F- S9C27B0 W1 R8 H4 C9C27B0 Z12
stack:F- R8 Z12
person:F- SCCC W1 H4 Z12
agent:F- S999 W1 R8 H4 C333 Z12
boundary:S2196F3 W1 H4 Z12
usecase:F- S2196F3 W2 Z12
interface:F- SE51C23 W1 H4 C222 Z12
action,process:F- SCCC W1 Z12
package:F- S2196F3 W2 R12 H4 Z12
arrow:S2196F3 W3 C222 Z12
node+,storage+:S2196F3
cloud+:F- S2196F3
class:F- S2196F3 W1 R8 H4 C222 Z11
object,state:F- S2196F3 W1 R8 H4 CCCC Z11
map,json:F- S1A78C2 W1 R8 H4 Z12
visibilityicon,a/circle,j/arrow:S1A78C2
class.header:F2196F3-1A78C2
stereotype:C222 Z11
spotclass:FFFF SCCC
spotinterface:FB7161C SFFF
spotenum:FFFAD33 SCC7A00
spotabstractclass:F70BF73 S3D8C40
spotannotation:FB052C0 S7D1F8D
s/start:F9C27B0 S1A78C2 H4
s/end:F- S9C27B0
s/branch,s/diamond:F- SCCC W1 H4
s/fork,s/syncbar:F4CAF50 H4
q/lifeline:SCCC W1
q/activation:F- S1A78C2 H4
q/group:S2196F3 W1 R8 C222 Z12
q/groupheader:FFFF S- W0 C9C27B0 Z12
q/separator:F- S666 R8 H4 C222 Z12
q/reference:S666 W1 R8 H4 C222
q/referenceheader:F- S- W0 C222 Z12
q/box:F- S666 W1 R8 C222 Z12
q/delay:C222 Z12
a/activity:F- S2196F3 W1 R8 H4
a/diamond:SCCC CCCC Z12
a/start:F9C27B0 H4
a/stop:F- H4
a/end:S9C27B0 W1 H4
a/activitybar:F4CAF50 S4CAF50 H4
a/partition:S2196F3 W1 R8 H4 Z12
a/swimlane:FFFF S9C27B0 W2 Z12
title:F- SCCC W1 R8 H0 Z20
legend:F- SCCC R8 C222
mainframe,n/server:F- S1A78C2 W1 R8 H4
m/node:F- S222 W1 R8 H4 P15 C222 Z12
m/arrow,w/arrow:S2196F3 W3
w/node:F- S222 W1 R8 H4 P15 C222
j/node:F- S1A78C2 W1 R20 N
j/highlight:F- N
g/task:F- S2196F3 R8 P6 G10 Z12
g/milestone:FFFF SCCC C9C27B0 Z12 Yitalic
g/undone,t/concise:F-
g/separator:S666 C222 Z12 Ybold
g/timeline:FFFF S1A78C2 CCCC Z12
g/closed:FCC7A00 CFF9800
n/network:F- S2196F3 H4 C1A78C2
n/group:F- S2196F3 C222
t/:S1A78C2 W1 Z12
e/:F- S1A78C2 Z12
r/:S1A78C2 N''',
  'metal': r'''
d10 g10 q5,10 P15 M30 D100 $393,B7410E,FFD700 O10,12
document:F-
*:C4682B4 NVerdana
component,collections:FE5E4E2-B7B6B5 SB7B6B5 W1 R8 Z12
rectangle:FFDFDFD-F2F2F2 SB7B6B5 W2 R8 Z12
node:FEAE9E8-E5E4E2 SE5E4E2 W1 C4D4D4D Z12
database,actor,control,entity:FE5E4E2-B7B6B5 SB7B6B5 W1 C4D4D4D Z12
folder:FEAE9E8-E5E4E2 SB7410E W2 R12 CB7410E Z12
frame:FEAE9E8-E5E4E2 S4682B4 W2 R8 Z12
cloud:FF2FCFE-EEE SF2FCFE W1 C4D4D4D Z12
artifact:FCDCDCD-9A9A9A S9A9A9A W1 R8 CFDFDFD Z12
storage:FFFDF33-CCAC00 SCCAC00 W1 CFDFDFD Z12
card:F5C85AD-29527A S4682B4 W1 R8 CFDFDFD Z12
queue:FE5E4E2-B7B6B5 SB7B6B5 W1 Z12
stack:FE5E4E2-B7B6B5 R8 Z12
hexagon,label:FE5E4E2-B7B6B5 SB7B6B5 W1 R8 CE5E4E2 Z12
person,action,process:FCDCDCD-9A9A9A S9A9A9A W1 CE5E4E2 Z12
agent:FFFA500 S999 W1 R8 C333 Z12
file:FCDCDCD-9A9A9A S737373 W1 R8 CF2F2F2 Z12
boundary:SB7B6B5 W1 C4D4D4D Z12
usecase:FE5E4E2-B7B6B5 SB7B6B5 W2 Z12
interface:FC5673E SB7410E W1 C4D4D4D Z12
package:FEAE9E8-E5E4E2 SB7B6B5 W2 R12 Z12
note:FC0D0E5-8D9DB2 S8D9DB2 W1 R15 CFDFDFD Z12
arrow:SE5E4E2 W3 C4D4D4D Z12
rectangle+,component+:FEAE9E8-E5E4E2 R15
package+,folder+:R22.5
node+,visibilityicon,a/stop,j/arrow:SB7B6B5
frame+,card+,q/collections:R15
cloud+,storage+:FEAE9E8-E5E4E2 SB7B6B5
database+:FEAE9E8-E5E4E2
class:FE5E4E2-B7B6B5 SB7B6B5 W1 R15 C4D4D4D Z11
object:FE5E4E2-B7B6B5 SB7B6B5 W1 R15 CFDFDFD Z11
map,json:F- SB7B6B5 W1 R15 Z12
class.header:FEAE9E8-B7B6B5
stereotype:C4D4D4D Z11
spotclass:FCDCDCD S9A9A9A
spotinterface:FC5673E S92340B
spotenum:FFFDF33 SCCAC00
spotabstractclass:F5CAD5C S297A29
spotannotation:F5C85AD S29527A
state:FE5E4E2-B7B6B5 SB7B6B5 W1 R15 CC0C0C0 Z11
s/start,a/start:F4682B4 SB7B6B5
s/end:F- S4682B4
s/branch,s/diamond:FC0C0C0-9A9A9A S9A9A9A W1
s/fork,s/syncbar:FCD7F32
q/participant:FE5E4E2-B7B6B5 SB7B6B5 W1 R15 Z12
q/lifeline:S9A9A9A W1
q/activation:FCDCDCD-9A9A9A SB7B6B5
q/group:FEAE9E8-E5E4E2 SB7B6B5 W1 R15 C4D4D4D Z12
q/groupheader:FC0C0C0 S- W0 Z12
q/separator:FFDFDFD-F2F2F2 S737373 R15 C4D4D4D Z12
q/reference:S737373 W1 R15 C4D4D4D
q/referenceheader:F- S- W0 C4D4D4D Z12
q/box:FF2F2F2 S737373 W1 R15 C4D4D4D Z12
q/delay:C4D4D4D Z12
a/activity,n/server:FE5E4E2-B7B6B5 SB7B6B5 W1 R15
a/diamond:FC0C0C0-9A9A9A S9A9A9A CFDFDFD Z12
a/circle,g/undone,t/concise:F-
a/end:S4682B4 W1
a/activitybar:FCD7F32 SCD7F32
a/partition:SE5E4E2 W1 R15 CB7B6B5 Z12
a/swimlane:FCDCDCD-C0C0C0 S4682B4 W2 CE5E4E2 Z12
title:FCDCDCD-9A9A9A S9A9A9A W1 R8 H0 CFDFDFD Z20
legend:FEAE9E8-E5E4E2 S9A9A9A
mainframe:F- SB7B6B5 W1 R15
m/node:FEAE9E8-E5E4E2 SE5E4E2 W1 R15 P15 C4D4D4D Z12
m/arrow,w/arrow:SE5E4E2 W3
w/node:FEAE9E8-E5E4E2 SE5E4E2 W1 R15 P15 C4D4D4D
j/node:FE5E4E2-B7B6B5 SB7B6B5 W1 R20 N
j/highlight:FE5E4E2-B7B6B5 N
g/task:FE5E4E2-B7B6B5 SE5E4E2 R15 P6 G10 Z12
g/milestone:FC0C0C0 S9A9A9A Z12 Yitalic
g/separator:FFDFDFD-F2F2F2 S737373 C4D4D4D Z12 Ybold
g/timeline:FC0C0C0 SB7B6B5 CFDFDFD Z12
g/closed:FCCAC00 CFDFDFD
n/network:FE5E4E2-B7B6B5 SE5E4E2 CB7B6B5
n/group:FEAE9E8-E5E4E2 SB7B6B5 C4D4D4D
t/:SB7B6B5 W1 Z12
e/:F- SB7B6B5 Z12
r/:SB7B6B5 N''',
  'mimeograph': r'''
d5 a-5 m-5 w-5 j-5 g5 e-5 r-5 q0,5 P5 M10 O9,17
document:FD9D3D0
*:C9275B6 NVerdana
component,rectangle,node,database,folder,frame,cloud,artifact,storage,card,queue,hexagon,person,agent,collections,file,actor,control,entity,usecase,interface,action,process,package,label,note,class,object,map,json,state,s/branch,s/diamond,q/participant,q/group,q/groupheader,q/separator,q/reference,q/referenceheader,q/box,a/activity,a/partition,a/swimlane,mainframe,m/node,w/node,j/node,n/server:FD9D3D0 S9275B6 W1
stack,j/highlight,g/undone,g/closed,t/concise:FD9D3D0
boundary,q/lifeline,a/end,w/arrow,t/:S9275B6 W1
arrow,visibilityicon,m/arrow,j/arrow,r/:S9275B6
spotclass,spotinterface,spotenum,spotabstractclass,spotannotation,s/start,s/end,q/activation,a/start,a/stop,g/milestone,g/separator,g/timeline,n/network,n/group,e/:FD9D3D0 S9275B6
s/fork,s/syncbar:F9275B6
a/activitybar:F9275B6 S9275B6
title:Z22
legend:F- S9275B6
g/task:FD9D3D0 S9275B6 G5
g/arrow:W1''',
  'minty': r'''
d10 g10 q5,10 P15 M40 D100 $56CC9D,FF7851,FFCE67 O10,12
document:F-
*:CFFF NVerdana
component,collections,q/participant:F86C8B5 S78C2AD W1 R8 Z12
rectangle:FF4A1A4 S78C2AD W2 R8 Z12
node:FF3969A SF8F9FA W1 CF8F9FA Z12
database,queue,actor,control,entity:F86C8B5 S78C2AD W1 Z12
folder:FF4A1A4 SFFCE67 W2 R12 CFFCE67 Z12
frame:FF4A1A4 S6CC3D5 W2 R8 C6CC3D5 Z12
cloud:FF2FCFE-EEE SF2FCFE W1 C343A40 Z12
artifact:F343A40 S2F343A W1 R8 CF8F9FA Z12
storage:FFFCE67 SE6B95D W1 Z12
card,note:F6CC3D5 S61B0C0 W1 R8 Z12
stack:F86C8B5 R8 Z12
hexagon,label:F86C8B5 S78C2AD W1 R8 C78C2AD Z12
person,action,process:FF4A1A4-F3969A SDB878B W1 C78C2AD Z12
agent:FFFCE67 SFFD376 W1 R8 C343A40 Z12
file:FDB878B SF8F9FA W1 R8 CF8F9FA Z12
boundary:S78C2AD W1 Z12
usecase:F86C8B5 S78C2AD W2 Z12
interface:FE66C49 SFF7851 W1 C343A40 Z12
package:FF3969A S78C2AD W2 R12 C78C2AD Z12
arrow:S78C2AD W3 Z12
rectangle+,database+,component+:FF3969A
node+:S78C2AD
cloud+,storage+:FF3969A S78C2AD
class:F86C8B5 S78C2AD W1 R8 C343A40 Z11
object,state:F86C8B5 S78C2AD W1 R8 Z11
map,json:F- S6CAF9C W1 R8 Z12
visibilityicon,j/arrow:S6CAF9C
stereotype:C343A40 Z11
spotclass:FF4A1A4 SDB878B
spotinterface:FFF8662 SE66C49
spotenum:FFFD376 SE6B95D
spotabstractclass:F67D1A7 S4DB88D
spotannotation:F7BC9D9 S61B0C0
s/start:F6CC3D5 S6CAF9C
s/end:F- S6CC3D5
s/branch,s/diamond:FF4A1A4 SDB878B W1
s/fork,s/syncbar:F56CC9D
q/lifeline:SF3969A W1
q/activation:FDB878B S6CAF9C
q/group:FF3969A S78C2AD W1 R8 C343A40 Z12
q/groupheader:FF3969A S- W0 C6CC3D5 Z12
q/separator:F343A40 S343A40 R8 CF8F9FA Z12
q/reference:S343A40 W1 R8 C343A40
q/referenceheader:FF3969A S- W0 C343A40 Z12
q/box:F- S343A40 W1 R8 C343A40 Z12
q/delay:C343A40 Z12
a/activity:F86C8B5 S78C2AD W1 R8
a/diamond:FF4A1A4 SDB878B Z12
a/circle:F- S6CAF9C
a/start:F6CC3D5
a/end:S6CC3D5 W1
a/activitybar:F56CC9D S56CC9D
a/partition:S78C2AD W1 R8 C78C2AD Z12
a/swimlane:FF4A1A4-F3969A S6CC3D5 W2 C78C2AD Z12
title:FF4A1A4-F3969A SDB878B W1 R8 H0 C6CAF9C Z20
legend:FF3969A SDB878B R8 CF8F9FA
mainframe:F- S6CAF9C W1 R8
m/node:FF3969A SF8F9FA W1 R8 P15 CF8F9FA Z12
m/arrow,w/arrow:S78C2AD W3
w/node:FF3969A SF8F9FA W1 R8 P15 CF8F9FA
j/node:F78C2AD-6CAF9C S6CAF9C W1 R20 N
j/highlight:F78C2AD-6CAF9C N
g/task:F86C8B5 S78C2AD R8 P6 G10 Z12
g/milestone:FF3969A SDB878B C6CC3D5 Z12 Yitalic
g/undone,t/concise:F-
g/separator:F343A40 S343A40 CF8F9FA Z12 Ybold
g/timeline:FF3969A S6CAF9C Z12
g/closed:FE6B95D
n/network:F86C8B5 S78C2AD C6CAF9C
n/server:F86C8B5 S6CAF9C W1 R8
n/group:FF3969A S78C2AD C343A40
t/:S6CAF9C W1 Z12
e/:F- S6CAF9C Z12
r/:S6CAF9C N''',
  'mono': r'''
d5 a-5 m-5 w-5 j-5 g5 e-5 r-5 q0,5 M5 O8,8
document:FFFFFFF
*:NHack
component,rectangle,node,database,folder,frame,cloud,artifact,storage,card,queue,hexagon,person,agent,collections,file,actor,control,entity,usecase,interface,action,process,package,label,note,class,object,map,json,state,s/branch,s/diamond,q/participant,q/box,a/activity,m/node,w/node,n/server:FFFF S000 W1
stack,j/highlight,g/milestone,t/concise:FFFF
boundary,q/lifeline,a/end,mainframe,w/arrow:S000 W1
arrow,visibilityicon,q/activation,m/arrow,r/:S000
stereotype:C666 Z10
spotclass,spotinterface,spotenum,spotabstractclass,spotannotation,s/start,s/end,a/start,a/stop,g/separator,n/network,n/group,e/:FFFF S000
s/fork,s/syncbar:F000
q/group,q/groupheader,q/separator,q/reference,q/referenceheader,a/partition,a/swimlane,j/node:FFFF W1
a/activitybar:F000 S000
title:Z22
header,footer:C999
g/task:F999 S000 G5
g/timeline:FFFF SCCC
g/note:W0.5
g/arrow:W1
g/closed:FEEE C000
t/:S000 W1 C000''',
  'plain': r'''
d5 a-5 m-5 w-5 j-5 g5 e-5 r-5 q0,5 P5 M10 O9,17
document:FFFFFFF
*:NVerdana
component,rectangle,node,database,folder,frame,cloud,artifact,storage,card,queue,hexagon,person,agent,collections,file,actor,control,entity,usecase,interface,action,process,package,label,note,class,object,map,json,state,s/branch,s/diamond,q/participant,q/box,a/activity,m/node,w/node,n/server:FFFF S000 W1
stack,j/highlight,g/milestone,t/concise:FFFF
boundary,q/lifeline,a/end,mainframe,w/arrow:S000 W1
arrow,visibilityicon,q/activation,m/arrow,r/:S000
spotclass,spotinterface,spotenum,spotabstractclass,spotannotation,s/start,s/end,a/start,a/stop,g/separator,g/timeline,n/network,n/group,e/:FFFF S000
s/fork,s/syncbar:F000
q/group,q/groupheader,q/separator,q/reference,q/referenceheader,a/partition,a/swimlane,j/node:FFFF W1
a/activitybar:F000 S000
title:Z22
legend:F-
header,footer:C000
g/task:FFFF S000 G5
g/arrow:W1
g/closed:FFFF C000
t/:S000 W1 C000''',
  'reddress-darkblue': r'''
 O8,11
document:F777777
*:CFFF NVerdana
component,rectangle,node,database,cloud,storage,queue,collections,usecase,object,state,q/participant,a/activity,m/node,w/node:F2E2E2E S1B1B1B Z11
folder,frame,artifact,card,stack,person,agent,file,action,process,package,map,json,q/group,q/groupheader,q/separator,q/reference,q/referenceheader,q/delay,a/partition,a/swimlane,title,caption,j/node,j/highlight,g/task,g/milestone,g/timeline,n/network,n/server,n/group,e/,r/:C000 N
hexagon,label:F2E2E2E S1B1B1B C000 N
actor,control,entity,interface,note:F1A66C2 S002642 Z11
boundary:S002642 Z11
arrow:SFFF CBBB Z11
class:F2E2E2E S1B1B1B CAAA Z11
stereotype:CAAA Z11 N
spotclass:F1A66C2 C000
s/branch,s/diamond:F2E2E2E S1B1B1B
q/lifeline:S1A66C2
q/activation:F575757
q/box:F575757 S767676 N
a/circle:FF1F1F1 S181818
a/start,a/stop:F222 S222
a/end:S222
legend:F- C000 N
header,footer:C888 N
mainframe:F777 C000 N
m/arrow,w/arrow:SFFF
g/separator:FE2E2F0 C000 N
g/closed:C989898
t/:C333 N''',
  'reddress-darkgreen': r'''
 O8,11
document:F777777
*:CFFF NVerdana
component,rectangle,node,database,cloud,storage,queue,collections,usecase,object,state,q/participant,a/activity,m/node,w/node:F2E2E2E S1B1B1B Z11
folder,frame,artifact,card,stack,person,agent,file,action,process,package,map,json,q/group,q/groupheader,q/separator,q/reference,q/referenceheader,q/delay,a/partition,a/swimlane,title,caption,j/node,j/highlight,g/task,g/milestone,g/timeline,n/network,n/server,n/group,e/,r/:C000 N
hexagon,label:F2E2E2E S1B1B1B C000 N
actor,control,entity,interface,note:F281 S130 Z11
boundary:S130 Z11
arrow:SFFF CBBB Z11
class:F2E2E2E S1B1B1B CAAA Z11
stereotype:CAAA Z11 N
spotclass:F281 C000
s/branch,s/diamond:F2E2E2E S1B1B1B
q/lifeline:S281
q/activation:F575757
q/box:F575757 S767676 N
a/circle:FF1F1F1 S181818
a/start,a/stop:F222 S222
a/end:S222
legend:F- C000 N
header,footer:C888 N
mainframe:F777 C000 N
m/arrow,w/arrow:SFFF
g/separator:FE2E2F0 C000 N
g/closed:C989898
t/:C333 N''',
  'reddress-darkorange': r'''
 O8,11
document:F777777
*:CFFF NVerdana
component,rectangle,node,database,cloud,storage,queue,collections,usecase,object,state,q/participant,a/activity,m/node,w/node:F2E2E2E S1B1B1B Z11
folder,frame,artifact,card,stack,person,agent,file,action,process,package,map,json,q/group,q/groupheader,q/separator,q/reference,q/referenceheader,q/delay,a/partition,a/swimlane,title,caption,j/node,j/highlight,g/task,g/milestone,g/timeline,n/network,n/server,n/group,e/,r/:C000 N
hexagon,label:F2E2E2E S1B1B1B C000 N
actor,control,entity,interface,note:FB60 S620 Z11
boundary:S620 Z11
arrow:SFFF CBBB Z11
class:F2E2E2E S1B1B1B CAAA Z11
stereotype:CAAA Z11 N
spotclass:FB60 C000
s/branch,s/diamond:F2E2E2E S1B1B1B
q/lifeline:SB60
q/activation:F575757
q/box:F575757 S767676 N
a/circle:FF1F1F1 S181818
a/start,a/stop:F222 S222
a/end:S222
legend:F- C000 N
header,footer:C888 N
mainframe:F777 C000 N
m/arrow,w/arrow:SFFF
g/separator:FE2E2F0 C000 N
g/closed:C989898
t/:C333 N''',
  'reddress-darkred': r'''
 O8,11
document:F777777
*:CFFF NVerdana
component,rectangle,node,database,cloud,storage,queue,collections,usecase,object,state,q/participant,a/activity,m/node,w/node:F2E2E2E S1B1B1B Z11
folder,frame,artifact,card,stack,person,agent,file,action,process,package,map,json,q/group,q/groupheader,q/separator,q/reference,q/referenceheader,q/delay,a/partition,a/swimlane,title,caption,j/node,j/highlight,g/task,g/milestone,g/timeline,n/network,n/server,n/group,e/,r/:C000 N
hexagon,label:F2E2E2E S1B1B1B C000 N
actor,control,entity,interface,note:F800 S300 Z11
boundary:S300 Z11
arrow:SFFF CBBB Z11
class:F2E2E2E S1B1B1B CAAA Z11
stereotype:CAAA Z11 N
spotclass:F800 C000
s/branch,s/diamond:F2E2E2E S1B1B1B
q/lifeline:S800
q/activation:F575757
q/box:F575757 S767676 N
a/circle:FF1F1F1 S181818
a/start,a/stop:F222 S222
a/end:S222
legend:F- C000 N
header,footer:C888 N
mainframe:F777 C000 N
m/arrow,w/arrow:SFFF
g/separator:FE2E2F0 C000 N
g/closed:C989898
t/:C333 N''',
  'reddress-lightblue': r'''
 O8,11
document:FFFFFFF
*:NVerdana
component,rectangle,node,database,cloud,storage,queue,collections,usecase,object,state,q/participant,a/activity,m/node,w/node:FCCC SAAA Z11
folder,frame,artifact,card,stack,person,agent,file,action,process,package,map,json,q/group,q/groupheader,q/separator,q/reference,q/referenceheader,q/delay,a/partition,a/swimlane,title,header,footer,caption,mainframe,j/node,j/highlight,g/task,g/milestone,g/timeline,n/network,n/server,n/group,t/,e/,r/:N
hexagon,label:FCCC SAAA N
actor,control,entity,interface,note:F2A86E2 S1A66C2 Z11
boundary:S1A66C2 Z11
arrow:S000 C333 Z11
class:FCCC SAAA C333 Z11
stereotype:C333 Z11 N
spotclass:F1A66C2
s/branch,s/diamond:FCCC SAAA
q/lifeline:S2A86E2
q/activation:FE0E0E0
q/box:FE0E0E0 SCCC N
a/circle:FF1F1F1 S181818
a/start,a/stop:F222 S222
a/end:S222
legend:F- N
m/arrow,w/arrow:S000
g/separator:FE2E2F0 N''',
  'reddress-lightgreen': r'''
 O8,11
document:FFFFFFF
*:NVerdana
component,rectangle,node,database,cloud,storage,queue,collections,usecase,object,state,q/participant,a/activity,m/node,w/node:FCCC SAAA Z11
folder,frame,artifact,card,stack,person,agent,file,action,process,package,map,json,q/group,q/groupheader,q/separator,q/reference,q/referenceheader,q/delay,a/partition,a/swimlane,title,header,footer,caption,mainframe,j/node,j/highlight,g/task,g/milestone,g/timeline,n/network,n/server,n/group,t/,e/,r/:N
hexagon,label:FCCC SAAA N
actor,control,entity,interface,note:F5B3 S382 Z11
boundary:S382 Z11
arrow:S000 C333 Z11
class:FCCC SAAA C333 Z11
stereotype:C333 Z11 N
spotclass:F382
s/branch,s/diamond:FCCC SAAA
q/lifeline:S5B3
q/activation:FE0E0E0
q/box:FE0E0E0 SCCC N
a/circle:FF1F1F1 S181818
a/start,a/stop:F222 S222
a/end:S222
legend:F- N
m/arrow,w/arrow:S000
g/separator:FE2E2F0 N''',
  'reddress-lightorange': r'''
 O8,11
document:FFFFFFF
*:NVerdana
component,rectangle,node,database,cloud,storage,queue,collections,usecase,object,state,q/participant,a/activity,m/node,w/node:FCCC SAAA Z11
folder,frame,artifact,card,stack,person,agent,file,action,process,package,map,json,q/group,q/groupheader,q/separator,q/reference,q/referenceheader,q/delay,a/partition,a/swimlane,title,header,footer,caption,mainframe,j/node,j/highlight,g/task,g/milestone,g/timeline,n/network,n/server,n/group,t/,e/,r/:N
hexagon,label:FCCC SAAA N
actor,control,entity,interface,note:FF80 SB60 Z11
boundary:SB60 Z11
arrow:S000 C333 Z11
class:FCCC SAAA C333 Z11
stereotype:C333 Z11 N
spotclass:FF80
s/branch,s/diamond:FCCC SAAA
q/lifeline:SF80
q/activation:FE0E0E0
q/box:FE0E0E0 SCCC N
a/circle:FF1F1F1 S181818
a/start,a/stop:F222 S222
a/end:S222
legend:F- N
m/arrow,w/arrow:S000
g/separator:FE2E2F0 N''',
  'reddress-lightred': r'''
 O8,11
document:FFFFFFF
*:NVerdana
component,rectangle,node,database,cloud,storage,queue,collections,usecase,object,state,q/participant,a/activity,m/node,w/node:FCCC SAAA Z11
folder,frame,artifact,card,stack,person,agent,file,action,process,package,map,json,q/group,q/groupheader,q/separator,q/reference,q/referenceheader,q/delay,a/partition,a/swimlane,title,header,footer,caption,mainframe,j/node,j/highlight,g/task,g/milestone,g/timeline,n/network,n/server,n/group,t/,e/,r/:N
hexagon,label:FCCC SAAA N
actor,control,entity,interface,note:FC03 SA03 Z11
boundary:SA03 Z11
arrow:S000 C333 Z11
class:FCCC SAAA C333 Z11
stereotype:C333 Z11 N
spotclass:FA03
s/branch,s/diamond:FCCC SAAA
q/lifeline:SC03
q/activation:FE0E0E0
q/box:FE0E0E0 SCCC N
a/circle:FF1F1F1 S181818
a/start,a/stop:F222 S222
a/end:S222
legend:F- N
m/arrow,w/arrow:S000
g/separator:FE2E2F0 N''',
  'sandstone': r'''
d10 g10 q5,10 P15 M40 D100 $93C54B,D9534F,F47C3C O10,12
document:F-
*:CFFF NVerdana
component,collections,q/participant:F325D88 S2D547A W1 R8 Z12
rectangle:F999890 S2D547A W2 R8 Z12
node:F8E8C84 SF8F5F0 W1 CF8F5F0 Z12
database,queue,actor,control,entity:F325D88 S2D547A W1 Z12
folder:F999890 SF47C3C W2 R12 CF47C3C Z12
frame:F999890 S29ABE0 W2 R8 C29ABE0 Z12
cloud:FF2FCFE-EEE SF2FCFE W1 C3E3F3A Z12
artifact:F3E3F3A S383934 W1 R8 CF8F5F0 Z12
storage:FF47C3C SDC7036 W1 Z12
card,note:F29ABE0 S259ACA W1 R8 Z12
stack:F325D88 R8 Z12
hexagon,label:F325D88 S2D547A W1 R8 C325D88 Z12
person,action,process:F999890-8E8C84 S807E77 W1 C325D88 Z12
agent:FF47C3C SF58950 W1 R8 C3E3F3A Z12
file:F807E77 SF8F5F0 W1 R8 CF8F5F0 Z12
boundary,t/:S2D547A W1 Z12
usecase:F325D88 S2D547A W2 Z12
interface:FC34B47 SD9534F W1 C3E3F3A Z12
package:F8E8C84 S325D88 W2 R12 C325D88 Z12
arrow:S325D88 W3 Z12
rectangle+,cloud+,database+,storage+,component+:F8E8C84 S325D88
node+:S325D88
class,object:F325D88 S2D547A W1 R8 Z11
map,json:F- S2D547A W1 R8 Z12
visibilityicon,a/stop,j/arrow:S2D547A
class.header:F476D94
stereotype:Z11
spotclass:F999890 S807E77
spotinterface:FAE423F SC34B47
spotenum:FF58950 SDC7036
spotabstractclass:F9ECB5D S84B144
spotannotation:F3EB3E3 S259ACA
state:F476D94 S2D547A W1 R8 Z11
s/start,a/start:F29ABE0 S2D547A
s/end:F- S29ABE0
s/branch,s/diamond:F999890 S807E77 W1
s/fork,s/syncbar:F93C54B
q/lifeline:S8E8C84 W1
q/activation:F807E77 S2D547A
q/group:F8E8C84 S325D88 W1 R8 C3E3F3A Z12
q/groupheader:F8E8C84 S- W0 C29ABE0 Z12
q/separator:F3E3F3A S3E3F3A R8 CF8F5F0 Z12
q/reference:S3E3F3A W1 R8 C3E3F3A
q/referenceheader:F8E8C84 S- W0 C3E3F3A Z12
q/box:F- S3E3F3A W1 R8 C3E3F3A Z12
q/delay:C3E3F3A Z12
a/activity,n/server:F325D88 S2D547A W1 R8
a/diamond:F999890 S807E77 Z12
a/circle,g/undone,t/concise:F-
a/end:S29ABE0 W1
a/activitybar:F93C54B S93C54B
a/partition:S325D88 W1 R8 C325D88 Z12
a/swimlane:F999890-8E8C84 S29ABE0 W2 C325D88 Z12
title:F999890-8E8C84 S807E77 W1 R8 H0 C325D88 Z20
legend:F8E8C84 S807E77 R8 CF8F5F0
mainframe:F- S2D547A W1 R8
m/node:F8E8C84 SF8F5F0 W1 R8 P15 CF8F5F0 Z12
m/arrow,w/arrow:S325D88 W3
w/node:F8E8C84 SF8F5F0 W1 R8 P15 CF8F5F0
j/node:F325D88-2D547A S2D547A W1 R20 N
j/highlight:F325D88-2D547A N
g/task:F325D88 S325D88 R8 P6 G10 Z12
g/milestone:F8E8C84 S807E77 C29ABE0 Z12 Yitalic
g/separator:F3E3F3A S3E3F3A CF8F5F0 Z12 Ybold
g/timeline:F8E8C84 S2D547A Z12
g/closed:FDC7036
n/network:F325D88 S325D88 C2D547A
n/group:F8E8C84 S325D88 C3E3F3A
e/:F- S2D547A Z12
r/:S2D547A N''',
  'silver': r'''
d10 g10 q5,10 P15 M30 D100 $393,F33,FFAE42 O10,12
document:F-
*:C369 NVerdana
component,collections:FEEE-BEBEBE SF1F1F1 W1 R8 Z12
rectangle:SF1F1F1 W2 R8 Z12
node:FF1F1F1-BEBEBE SF1F1F1 W1 Z12
database,actor:FEEE-BEBEBE SF1F1F1 W1 C303030 Z12
folder:FEEE-BEBEBE SFFAE42 W2 R12 CFFAE42 Z12
frame:FEEE-BEBEBE S369 W2 R8 Z12
cloud:FF2FCFE-EEE SF2FCFE W1 C303030 Z12
artifact:FDEDEDE-ABABAB SABABAB W1 R8 CFFF Z12
storage:FFFBE68-FFAE42 SFFAE42 W1 CFFF Z12
card:F5C85AD-369 S369 W1 R8 CFFF Z12
queue,control,entity:FEEE-BEBEBE SF1F1F1 W1 Z12
stack:FEEE-BEBEBE R8 Z12
hexagon,label:FEEE-BEBEBE SF1F1F1 W1 R8 CEEE Z12
person,action,process:FDEDEDE-D6D6D6 SABABAB W1 CEEE Z12
agent:FFFA500 S999 W1 R8 C333 Z12
file:FDEDEDE-D6D6D6 SFFF W1 R8 CFFF Z12
boundary:SF1F1F1 W1 Z12
usecase:FEEE-BEBEBE SF1F1F1 W2 Z12
interface:FFF5C5C SF33 W1 C303030 Z12
package:FEEE-BEBEBE SF1F1F1 W2 R12 Z12
note:F5C85AD-369 S369 W1 R15 CFFF Z12
arrow:SEEE W3 C303030 Z12
rectangle+:FEEE-BEBEBE R15
package+,folder+:R22.5
node+:FEEE-BEBEBE
frame+,card+,component+,q/collections:R15
cloud+,storage+:FEEE-BEBEBE SF1F1F1
class:FEEE-BEBEBE SF1F1F1 W1 R15 C303030 Z9
object,state:FEEE-BEBEBE SF1F1F1 W1 R15 CFFF Z11
map,json:F- SBEBEBE W1 R15 Z12
visibilityicon,j/arrow:SBEBEBE
class.header:FF1F1F1-BEBEBE
stereotype:C303030 Z9
spotclass:FDEDEDE SABABAB
spotinterface:FFF5C5C SCC2929
spotenum:FFFBE68 SCC8B35
spotabstractclass:F5CAD5C S297A29
spotannotation:F5C85AD S29527A
s/start:F369 SBEBEBE
s/end:F- S369
s/branch,s/diamond:FD6D6D6-ABABAB SABABAB W1
s/fork,s/syncbar:F393
q/participant:FEEE-BEBEBE SF1F1F1 W1 R15 Z12
q/lifeline:SABABAB W1
q/activation:FDEDEDE SBEBEBE
q/group:FEEE-BEBEBE SF1F1F1 W1 R15 C303030 Z12
q/groupheader:FD6D6D6 S- W0 Z12
q/separator:FFFF S737373 R15 C303030 Z12
q/reference:S737373 W1 R15 C303030
q/referenceheader:F- S- W0 C303030 Z12
q/box:FFFF S737373 W1 R15 C303030 Z12
q/delay:C303030 Z12
a/activity:FEEE-BEBEBE SF1F1F1 W1 R15
a/diamond:FD6D6D6-ABABAB SABABAB CFFF Z12
a/circle:F- SBEBEBE
a/start:F369
a/end:S369 W1
a/activitybar:F393 S393
a/partition:SEEE W1 R15 CBEBEBE Z12
a/swimlane:FDEDEDE-D6D6D6 S369 W2 CEEE Z12
title:FDEDEDE-D6D6D6 SABABAB W1 R8 H0 CEEE Z20
legend:FD6D6D6 SABABAB CFFF
mainframe:F- SBEBEBE W1 R15
m/node:FF1F1F1-BEBEBE SF1F1F1 W1 R15 P15 Z12
m/arrow,w/arrow:SEEE W3
w/node:FF1F1F1-BEBEBE SF1F1F1 W1 R15 P15
j/node:FEEE-BEBEBE SBEBEBE W1 R20 N
j/highlight:FEEE-BEBEBE N
g/task:FEEE-BEBEBE SEEE R15 P6 G10 Z12
g/milestone:FD6D6D6 SABABAB Z12 Yitalic
g/undone,t/concise:F-
g/separator:FFFF S737373 C303030 Z12 Ybold
g/timeline:FD6D6D6 SBEBEBE CFFF Z12
g/closed:FCC8B35 CFFF
n/network:FEEE-BEBEBE SEEE CBEBEBE
n/server:FEEE-BEBEBE SBEBEBE W1 R15
n/group:FEEE-BEBEBE SF1F1F1 C303030
t/:SBEBEBE W1 Z12
e/:F- SBEBEBE Z12
r/:SBEBEBE N''',
  'sketchy': r'''
d10 g10 q5,10 P15 M40 D100 I $28A745,DC3545,FFC107 O10,12
document:F-
*:CFFF NSegoe Print
component,collections,q/participant:F474747 S333 W1 R8 Z12
rectangle:F666 S333 W2 R8 Z12
node:F555 SFFF W1 Z12
database,queue,actor,control,entity:F474747 S333 W1 Z12
folder:F666 SFFC107 W2 R12 CFFC107 Z12
frame:F666 S17A2B8 W2 R8 C17A2B8 Z12
cloud:FF2FCFE-EEE SF2FCFE W1 C555 Z12
artifact:F555 S4D4D4D W1 R8 Z12
storage:FFFC107 SE6AE06 W1 Z12
card,note:F17A2B8 S1592A6 W1 R8 Z12
stack:F474747 R8 Z12
hexagon,label:F474747 S333 W1 R8 C333 Z12
person,action,process:F666-555 S4D4D4D W1 C333 Z12
agent:FFFC107 SFFC720 W1 R8 C555 Z12
file:F4D4D4D SFFF W1 R8 Z12
boundary:S333 W1 Z12
usecase:F474747 S333 W2 Z12
interface:FC6303E SDC3545 W1 C555 Z12
package:F555 S333 W2 R12 C333 Z12
arrow:S333 W3 Z12
rectangle+,database+,component+:F555
node+:S333
cloud+,storage+:F555 S333
class,object,state:F474747 S333 W1 R8 Z11
map,json:F- S2E2E2E W1 R8 Z12
visibilityicon,j/arrow:S2E2E2E
stereotype:Z11
spotclass:F666 S4D4D4D
spotinterface:FE04958 SC6303E
spotenum:FFFC720 SE6AE06
spotabstractclass:F3EB058 S24963E
spotannotation:F2EABBF S1592A6
s/start:F17A2B8 S2E2E2E
s/end:F- S17A2B8
s/branch,s/diamond:F666 S4D4D4D W1
s/fork,s/syncbar:F28A745
q/lifeline:S555 W1
q/activation:F4D4D4D S2E2E2E
q/group:F555 S333 W1 R8 C555 Z12
q/groupheader:F555 S- W0 C17A2B8 Z12
q/separator:F555 S555 R8 Z12
q/reference:S555 W1 R8 C555
q/referenceheader:F555 S- W0 C555 Z12
q/box:F- S555 W1 R8 C555 Z12
q/delay:C555 Z12
a/activity:F474747 S333 W1 R8
a/diamond:F666 S4D4D4D Z12
a/circle:F- S2E2E2E
a/start:F17A2B8
a/end:S17A2B8 W1
a/activitybar:F28A745 S28A745
a/partition:S333 W1 R8 C333 Z12
a/swimlane:F666-555 S17A2B8 W2 Z12
title:F666-555 S4D4D4D W1 R8 H0 Z20
legend:F555 S4D4D4D R8
mainframe:F- S2E2E2E W1 R8
m/node:F555 SFFF W1 R8 P15 Z12
m/arrow,w/arrow:S333 W3
w/node:F555 SFFF W1 R8 P15
j/node:F333-2E2E2E S2E2E2E W1 R20 N
j/highlight:F333-2E2E2E N
g/task:F474747 S333 R8 P6 G10 Z12
g/milestone:F555 S4D4D4D C17A2B8 Z12 Yitalic
g/undone,t/concise:F-
g/separator:F555 S555 Z12 Ybold
g/timeline:F555 S2E2E2E Z12
g/closed:FE6AE06
n/network:F474747 S333 C2E2E2E
n/server:F474747 S2E2E2E W1 R8
n/group:F555 S333 C555
t/:S2E2E2E W1 Z12
e/:F- S2E2E2E Z12
r/:S2E2E2E N''',
  'sketchy-outline': r'''
d10 g10 q5,10 P15 M40 D100 I $28A745,DC3545,FFC107 O10,12
document:F-
*:C2E2E2E NSegoe Print
component,collections,q/participant:F- S333 W1 R8 Z12
rectangle:F- S333 W2 R8 Z12
node:F- SFFF W1 CFFF Z12
database,queue,actor,control,entity:F- S333 W1 Z12
folder:F- SFFC107 W2 R12 CFFC107 Z12
frame:F- S17A2B8 W2 R8 C17A2B8 Z12
cloud:F- SF2FCFE W1 Z12
artifact:F- S4D4D4D W1 R8 C4D4D4D Z12
storage:F- SE6AE06 W1 CE6AE06 Z12
card:F- S1592A6 W1 R8 C1592A6 Z12
stack:F- R8 Z12
hexagon,label:F- S333 W1 R8 C333 Z12
person,action,process:F- S4D4D4D W1 C333 Z12
agent:FFFC107 SFFC720 W1 R8 C555 Z12
file:F- SFFF W1 R8 CFFF Z12
boundary:S333 W1 Z12
usecase:F- S333 W2 Z12
interface:F- SDC3545 W1 C555 Z12
package:F- S333 W2 R12 C333 Z12
note:F17A2B8 S1592A6 W1 R8 CFFF Z12
arrow:S333 W3 Z12
node+,cloud+,storage+:S333
class:F- S333 W1 R8 C555 Z11
object:F- S333 W1 R8 Z11
map,json:F- S2E2E2E W1 R8 Z12
visibilityicon,a/circle,j/arrow:S2E2E2E
stereotype:C555 Z11
spotclass:F- S4D4D4D
spotinterface:F- SC6303E
spotenum:F- SE6AE06
spotabstractclass:F- S24963E
spotannotation:F- S1592A6
state:F- S333 W1 R8 CFFF Z11
s/start:F17A2B8 S2E2E2E
s/end:F- S17A2B8
s/branch,s/diamond:F- S4D4D4D W1
s/fork,s/syncbar:F28A745
q/lifeline:S555 W1
q/activation:F4D4D4D S2E2E2E
q/group:S333 W1 R8 C555 Z12
q/groupheader:F555 S- W0 C17A2B8 Z12
q/separator:F555 S555 R8 CFFF Z12
q/reference:S555 W1 R8 C555
q/referenceheader:F555 S- W0 C555 Z12
q/box:F- S555 W1 R8 C555 Z12
q/delay:C555 Z12
a/activity:F- S333 W1 R8
a/diamond:S4D4D4D Z12
a/start:F17A2B8
a/stop,g/undone,t/concise:F-
a/end:S17A2B8 W1
a/activitybar:F28A745 S28A745
a/partition:S333 W1 R8 C333 Z12
a/swimlane:S17A2B8 W2 Z12
title:F- S4D4D4D W1 R8 H0 Z20
legend:F- S4D4D4D R8
mainframe,n/server:F- S2E2E2E W1 R8
m/node:F- SFFF W1 R8 P15 CFFF Z12
m/arrow,w/arrow:S333 W3
w/node:F- SFFF W1 R8 P15 CFFF
j/node:F- S2E2E2E W1 R20 N
j/highlight:F- N
g/task:F- S333 R8 P6 G10 Z12
g/milestone:F555 S4D4D4D C17A2B8 Z12 Yitalic
g/separator:F555 S555 CFFF Z12 Ybold
g/timeline:F555 S2E2E2E CFFF Z12
g/closed:FE6AE06 CFFF
n/network:F- S333
n/group:F- S333 C555
t/:S2E2E2E W1 Z12
e/:F- S2E2E2E Z12
r/:S2E2E2E N''',
  'spacelab': r'''
d10 g10 q5,10 P15 M40 D100 $3CB521,CD0200,D47500 O10,12
document:F-
*:CFFF NVerdana
component,collections,q/participant:F7C9AB9-304D6D S304D6D W1 R8 Z12
rectangle:FB8B8B8-6B6B6B S304D6D W2 R8 Z12
node:F999 SEEE W1 CEEE Z12
database,queue,actor,control,entity:F7C9AB9-304D6D S304D6D W1 Z12
folder:FB8B8B8-6B6B6B SD47500 W2 R12 CD47500 Z12
frame:FB8B8B8-6B6B6B S3399F3 W2 R8 C3399F3 Z12
cloud:FF2FCFE-EEE SF2FCFE W1 C333 Z12
artifact:F333 S242424 W1 R8 CEEE Z12
storage:FD47500 S945200 W1 Z12
card,note:F70B8F7-246BAA S246BAA W1 R8 Z12
stack:F7C9AB9-304D6D R8 Z12
hexagon,label:F7C9AB9-304D6D S304D6D W1 R8 C446E9B Z12
person,action,process:FB8B8B8-999 S6B6B6B W1 C446E9B Z12
agent:FD47500 SE19E4D W1 R8 C333 Z12
file:F6B6B6B SEEE W1 R8 CEEE Z12
boundary,t/:S304D6D W1 Z12
usecase:F7C9AB9-304D6D S304D6D W2 Z12
interface:F900100 SCD0200 W1 C333 Z12
package:FB8B8B8-6B6B6B S446E9B W2 R12 C446E9B Z12
arrow:S446E9B W3 Z12
rectangle+:S446E9B
node+,cloud+,database+,storage+,component+:FB8B8B8-6B6B6B S446E9B
class:F7C9AB9-304D6D S304D6D W1 R8 CEEE Z11
object,state:F7C9AB9-304D6D S304D6D W1 R8 Z11
map,json:F- S304D6D W1 R8 Z12
visibilityicon,a/stop,j/arrow:S304D6D
class.header:F7C9AB9-446E9B
stereotype:CEEE Z11
spotclass:FB8B8B8 S6B6B6B
spotinterface:FDC4E4D S900100
spotenum:FE19E4D S945200
spotabstractclass:F4CBC5C S32A243
spotannotation:F70B8F7 S246BAA
s/start,a/start:F3399F3 S304D6D
s/end:F- S3399F3
s/branch,s/diamond:FB8B8B8-6B6B6B S6B6B6B W1
s/fork,s/syncbar:F3CB521
q/lifeline:S999 W1
q/activation:F6B6B6B S304D6D
q/group:FB8B8B8-6B6B6B S446E9B W1 R8 C333 Z12
q/groupheader:F6B6B6B S- W0 C3399F3 Z12
q/separator:F707070-242424 S333 R8 CEEE Z12
q/reference:S333 W1 R8 C333
q/referenceheader:F6B6B6B S- W0 C333 Z12
q/box:F- S333 W1 R8 C333 Z12
q/delay:C333 Z12
a/activity,n/server:F7C9AB9-304D6D S304D6D W1 R8
a/diamond:FB8B8B8-6B6B6B S6B6B6B Z12
a/circle,g/undone,t/concise:F-
a/end:S3399F3 W1
a/activitybar:F3CB521 S3CB521
a/partition:S446E9B W1 R8 C446E9B Z12
a/swimlane:FB8B8B8-999 S3399F3 W2 C304D6D Z12
title:FB8B8B8-999 S6B6B6B W1 R8 H0 C304D6D Z20
legend:F999 S6B6B6B R8 CEEE
mainframe:F- S304D6D W1 R8
m/node:F999 SEEE W1 R8 P15 CEEE Z12
m/arrow,w/arrow:S446E9B W3
w/node:F999 SEEE W1 R8 P15 CEEE
j/node:F446E9B-304D6D S304D6D W1 R20 N
j/highlight:F446E9B-304D6D N
g/task:F7C9AB9-304D6D S446E9B R8 P6 G10 Z12
g/milestone:F999 S6B6B6B C3399F3 Z12 Yitalic
g/separator:F707070-242424 S333 CEEE Z12 Ybold
g/timeline:F999 S304D6D Z12
g/closed:F945200
n/network:F7C9AB9-304D6D S446E9B C304D6D
n/group:FB8B8B8-6B6B6B S446E9B C333
e/:F- S304D6D Z12
r/:S304D6D N''',
  'spacelab-white': r'''
d10 g10 q5,10 P15 M40 D100 $3CB521,CD0200,D47500 O10,12
document:FFFFFFF
*:CFFF NVerdana
component,collections,q/participant:F7C9AB9-304D6D S304D6D W1 R8 Z12
rectangle:FB8B8B8-6B6B6B S304D6D W2 R8 Z12
node:F999 SEEE W1 CEEE Z12
database,queue,actor,control,entity:F7C9AB9-304D6D S304D6D W1 Z12
folder:FB8B8B8-6B6B6B SD47500 W2 R12 CD47500 Z12
frame:FB8B8B8-6B6B6B S3399F3 W2 R8 C3399F3 Z12
cloud:FF2FCFE-EEE SF2FCFE W1 C333 Z12
artifact:F333 S242424 W1 R8 CEEE Z12
storage:FD47500 S945200 W1 Z12
card,note:F70B8F7-246BAA S246BAA W1 R8 Z12
stack:F7C9AB9-304D6D R8 Z12
hexagon,label:F7C9AB9-304D6D S304D6D W1 R8 C446E9B Z12
person,action,process:FB8B8B8-999 S6B6B6B W1 C446E9B Z12
agent:FD47500 SE19E4D W1 R8 C333 Z12
file:F6B6B6B SEEE W1 R8 CEEE Z12
boundary,t/:S304D6D W1 Z12
usecase:F7C9AB9-304D6D S304D6D W2 Z12
interface:F900100 SCD0200 W1 C333 Z12
package:FB8B8B8-6B6B6B S446E9B W2 R12 C446E9B Z12
arrow:S446E9B W3 Z12
rectangle+:S446E9B
node+,cloud+,database+,storage+,component+:FB8B8B8-6B6B6B S446E9B
class:F7C9AB9-304D6D S304D6D W1 R8 CEEE Z11
object,state:F7C9AB9-304D6D S304D6D W1 R8 Z11
map,json:FFFF S304D6D W1 R8 Z12
visibilityicon,a/stop,j/arrow:S304D6D
class.header:F7C9AB9-446E9B
stereotype:CEEE Z11
spotclass:FB8B8B8 S6B6B6B
spotinterface:FDC4E4D S900100
spotenum:FE19E4D S945200
spotabstractclass:F4CBC5C S32A243
spotannotation:F70B8F7 S246BAA
s/start,a/start:F3399F3 S304D6D
s/end:FFFF S3399F3
s/branch,s/diamond:FB8B8B8-6B6B6B S6B6B6B W1
s/fork,s/syncbar:F3CB521
q/lifeline:S999 W1
q/activation:F6B6B6B S304D6D
q/group:FB8B8B8-6B6B6B S446E9B W1 R8 C333 Z12
q/groupheader:F6B6B6B S- W0 C3399F3 Z12
q/separator:F707070-242424 S333 R8 CEEE Z12
q/reference:FFFF S333 W1 R8 C333
q/referenceheader:F6B6B6B S- W0 C333 Z12
q/box:FFFF S333 W1 R8 C333 Z12
q/delay:C333 Z12
a/activity,n/server:F7C9AB9-304D6D S304D6D W1 R8
a/diamond:FB8B8B8-6B6B6B S6B6B6B Z12
a/circle,t/concise:FFFF
a/end:S3399F3 W1
a/activitybar:F3CB521 S3CB521
a/partition:FFFF S446E9B W1 R8 C446E9B Z12
a/swimlane:FB8B8B8-999 S3399F3 W2 C304D6D Z12
title:FB8B8B8-999 S6B6B6B W1 R8 H0 C304D6D Z20
legend:F999 S6B6B6B R8 CEEE
mainframe:S304D6D W1 R8
m/node:F999 SEEE W1 R8 P15 CEEE Z12
m/arrow,w/arrow:S446E9B W3
w/node:F999 SEEE W1 R8 P15 CEEE
j/node:F446E9B-304D6D S304D6D W1 R20 N
j/highlight:F446E9B-304D6D N
g/task:F7C9AB9-304D6D S446E9B R8 P6 G10 Z12
g/milestone:F999 S6B6B6B C3399F3 Z12 Yitalic
g/separator:F707070-242424 S333 CEEE Z12 Ybold
g/timeline:F999 S304D6D Z12
g/closed:F945200
n/network:F7C9AB9-304D6D S446E9B C304D6D
n/group:FB8B8B8-6B6B6B S446E9B C333
e/:FFFF S304D6D Z12
r/:S304D6D N''',
  'sunlust': r'''

document:FFDF6E3
*:NDejavu Serif
component,rectangle,hexagon,agent,label,q/participant:FC2F0FF S268BD2 W2 R15
node:FC9FFC9 S859900 W2
database,cloud,storage,queue:FCCF S6C71C4 W2
folder:FF8E7C0 SCB4B16 W2 R22.5
frame,class,map:FFFE0E0 SDC322F W2 R15
artifact,file,m/node,w/node:FC9FFC9 S859900 W2 R15
card:FF8E7C0 SCB4B16 W2 R15
stack:FCCF R15
person,actor,control,entity:FFFC SB58900 W2
collections:FCCF S6C71C4 W2 R15
boundary:SB58900 W2
usecase:FF8E7C0 SCB4B16 W2
interface:FFFE0E0 SDC322F W2
package:FFFE0E0 SDC322F W2 R22.5
note:FFFC SB58900 W2 R15
arrow,m/arrow,w/arrow:S657B83 W2
rectangle+,node+,component+,g/milestone,n/group:FFFE0E0 SDC322F
object,json,q/separator,q/reference,q/box:R15
state,a/activity:F- S6C71C4 W2 R15
s/branch,s/diamond:F- SDC322F W2
q/lifeline:SB58900
q/group:FFFE0E0 SDC322F R15
a/diamond:SDC322F
a/circle:FF1F1F1 S181818 W0.5
a/start,a/stop:F222 S222 W1
a/end:S222 W1.5
a/partition:FF8E7C0 SCB4B16 R15
a/swimlane,j/arrow:S657B83
legend:NVL Gothic
mainframe,n/server:FFDF6E3 R15
j/node:FC9FFC9 S859900 N
j/highlight:FC9FFC9 N
g/task:FCCF S6C71C4 R15
g/undone,g/separator,g/timeline,g/closed,n/network:FFDF6E3
r/:N''',
  'superhero': r'''
d10 g10 q5,10 P15 M40 D100 $5CB85C,D9534F,F0AD4E O10,12
document:F-
*:CFFF NVerdana
component,collections:FDF691A SE58748 W1 R8 Z12
rectangle:F3E4A56 SE58748 W2 R8 Z12
node:F4E5D6C SABB6C2 W1 CABB6C2 Z12
database,queue,actor,control,entity:FDF691A SE58748 W1 Z12
folder:F3E4A56 SF0AD4E W2 R12 CF0AD4E Z12
frame:F3E4A56 S5BC0DE W2 R8 C5BC0DE Z12
cloud:FABB6C2-000 SABB6C2 W1 C4E5D6C Z12
artifact:F4E5D6C S717D89 W1 R8 CABB6C2 Z12
storage:FF0AD4E SF3BD71 W1 Z12
card,note:F5BC0DE S7CCDE5 W1 R8 Z12
stack:FDF691A R8 Z12
hexagon,label:FDF691A SE58748 W1 R8 CDF691A Z12
person,action,process:F3E4A56-4E5D6C S717D89 W1 CDF691A Z12
agent:FF0AD4E SC08A3E W1 R8 C4E5D6C Z12
file:F717D89 SABB6C2 W1 R8 CABB6C2 Z12
boundary,t/:SE58748 W1 Z12
usecase:FDF691A SE58748 W2 Z12
interface:FE17572 SD9534F W1 C4E5D6C Z12
package:F4E5D6C SDF691A W2 R12 CDF691A Z12
arrow:SDF691A W3 Z12
rectangle+,cloud+,database+,storage+,component+:F4E5D6C SDF691A
node+:SDF691A
class:FDF691A SE58748 W1 R8 C4E5D6C Z11
object,state:FDF691A SE58748 W1 R8 Z11
map,json:F- SE58748 W1 R8 Z12
visibilityicon,a/stop,j/arrow:SE58748
class.header:FB25415
stereotype:C4E5D6C Z11
spotclass:F3E4A56 S717D89
spotinterface:FAE423F SE17572
spotenum:FC08A3E SF3BD71
spotabstractclass:F5F8F00 S4A934A
spotannotation:F499AB2 S7CCDE5
s/start,a/start:F5BC0DE SE58748
s/end:F- S5BC0DE
s/branch,s/diamond:F3E4A56 S717D89 W1
s/fork,s/syncbar:F5CB85C
q/participant:FDF691A SE58748 W2 R8 Z12
q/lifeline:S4E5D6C W1
q/activation:F717D89 SE58748
q/group:F4E5D6C SDF691A W1 R8 C4E5D6C Z12
q/groupheader:F4E5D6C S- W0 C5BC0DE Z12
q/separator:F4E5D6C S4E5D6C R8 CABB6C2 Z12
q/reference:S4E5D6C W1 R8 C4E5D6C
q/referenceheader:F4E5D6C S- W0 C4E5D6C Z12
q/box:F- S4E5D6C W1 R8 C4E5D6C Z12
q/delay:C4E5D6C Z12
a/activity,n/server:FDF691A SE58748 W1 R8
a/diamond:F3E4A56 S717D89 Z12
a/circle,g/undone,t/concise:F-
a/end:S5BC0DE W1
a/activitybar:F5CB85C S5CB85C
a/partition:SDF691A W1 R8 CDF691A Z12
a/swimlane:F3E4A56-4E5D6C S5BC0DE W2 CDF691A Z12
title:F3E4A56-4E5D6C S717D89 W1 R8 H0 CDF691A Z20
legend:F4E5D6C S717D89 R8 CABB6C2
mainframe:F- SE58748 W1 R8
m/node:F4E5D6C SABB6C2 W1 R8 P15 CABB6C2 Z12
m/arrow,w/arrow:SDF691A W3
w/node:F4E5D6C SABB6C2 W1 R8 P15 CABB6C2
j/node:FDF691A-E58748 SE58748 W1 R20 N
j/highlight:FDF691A-E58748 N
g/task:FDF691A SDF691A R8 P6 G10 Z12
g/milestone:F4E5D6C S717D89 C5BC0DE Z12 Yitalic
g/separator:F4E5D6C S4E5D6C CABB6C2 Z12 Ybold
g/timeline:F4E5D6C SE58748 Z12
g/closed:FF3BD71
n/network:FDF691A SDF691A CB25415
n/group:F4E5D6C SDF691A C4E5D6C
e/:F- SE58748 Z12
r/:SE58748 N''',
  'superhero-outline': r'''
d10 g10 q5,10 P15 M40 D100 $5CB85C,D9534F,F0AD4E O10,12
document:F-
*:CDF691A NVerdana
component,hexagon,collections,label,map,json,q/participant:F- SE58748 W1 R8 Z12
rectangle:F- SE58748 W2 R8 Z12
node:F- SABB6C2 W1 CABB6C2 Z12
database,queue,actor,control,entity:F- SE58748 W1 Z12
folder:F- SF0AD4E W2 R12 CF0AD4E Z12
frame:F- S5BC0DE W2 R8 C5BC0DE Z12
cloud:F- SF2FCFE W1 C4E5D6C Z12
artifact:F- S717D89 W1 R8 CABB6C2 Z12
storage:F- SF3BD71 W1 CF0AD4E Z12
card:F- S5BC0DE W1 R8 C5BC0DE Z12
stack:F- R8 Z12
person,action,process:F- S717D89 W1 Z12
agent:F- SC08A3E W1 R8 C4E5D6C Z12
file:F- SABB6C2 W1 R8 CABB6C2 Z12
boundary,t/:SE58748 W1 Z12
usecase:F- SE58748 W2 Z12
interface:F- SD9534F W1 C4E5D6C Z12
package:F- SDF691A W2 R12 Z12
note:F- S7CCDE5 W1 R8 C7CCDE5 Z12
arrow:SDF691A W3 CFFF Z12
rectangle+,node+,cloud+,database+,storage+,component+:SDF691A
class:F- SE58748 W1 R8 C4E5D6C Z11
object,state:F- SE58748 W1 R8 C717D89 Z11
visibilityicon,j/arrow:SE58748
class.header:FB25415
stereotype:C4E5D6C Z11
spotclass:F717D89 S3E4A56
spotinterface:FAE423F SE17572
spotenum:FC08A3E SF3BD71
spotabstractclass:F5F8F00 S4A934A
spotannotation:F499AB2 S7CCDE5
s/start,a/start:F5BC0DE SE58748
s/end:F- S5BC0DE
s/branch,s/diamond:F- S717D89 W1
s/fork,s/syncbar:F5CB85C
q/lifeline:S4E5D6C W1
q/activation,a/stop:F- SE58748
q/group:SDF691A W1 R8 C4E5D6C Z12
q/groupheader:F- S- W0 C5BC0DE Z12
q/separator:F- S4E5D6C R8 CABB6C2 Z12
q/reference:SABB6C2 W1 R8 CABB6C2
q/referenceheader:F- S- W0 CABB6C2 Z12
q/box:F- S4E5D6C W1 R8 C4E5D6C Z12
q/delay:C4E5D6C Z12
a/activity,mainframe,n/server:F- SE58748 W1 R8
a/diamond:S717D89 C717D89 Z12
a/end:S5BC0DE W1
a/activitybar:F5CB85C S5CB85C
a/partition:SDF691A W1 R8 Z12
a/swimlane:F3E4A56-4E5D6C S5BC0DE W2 Z12
title:F- S717D89 W1 R8 H0 Z20
legend:F- S717D89 R8 CABB6C2
m/node:F- SABB6C2 W1 R8 P15 CABB6C2 Z12
m/arrow,w/arrow:SDF691A W3
w/node:F- SABB6C2 W1 R8 P15 CABB6C2
j/node:F- SE58748 W1 R20 N
j/highlight:F- N
g/task:F- SDF691A R8 P6 G10 Z12
g/milestone:F4E5D6C S717D89 C5BC0DE Z12 Yitalic
g/undone,t/concise:F-
g/separator:S4E5D6C CABB6C2 Z12 Ybold
g/timeline:F4E5D6C SE58748 C717D89 Z12
g/closed:FF3BD71 CF0AD4E
n/network:F- SDF691A CB25415
n/group:F- SDF691A C4E5D6C
e/:F- SE58748 Z12
r/:SE58748 N''',
  'toy': r'''

document:FDDDDDD
component,rectangle,frame,artifact,card,stack,hexagon,agent,file,label,class,object,map,json,state,q/reference,q/box,a/activity,a/partition,m/node,w/node,g/task,n/server:R7
database:F98DDDE S454645 C454645
folder,package:R10.5
queue:FFF6F61 S454645 W1.5 CFFF
collections:FFF6F61 S454645 W1.5 R7 C454645
actor:F454645 S454645 C454645
boundary,q/groupheader,g/separator,n/group:S454645 C454645
control,entity:FFFDA29 S454645 C454645
note:F90EE90 S454645 W1 R7 C454645
arrow,rectangle+,node+,frame+,cloud+,storage+,card+,component+,q/lifeline,m/arrow,w/arrow:S454645
package+,folder+:S454645 W1
q/participant:FFF6F61 S454645 W1.5 R7 CFFF
q/group,q/separator:S454645 W1 R7 C454645
legend:F- R7
mainframe:FDDD R7''',
  'united': r'''
d10 g10 q5,10 P15 M40 D100 $38B44A,DF382C,EFB73E O10,12
document:F-
*:CFFF NVerdana
component,collections,q/participant:FE95420 SD24C1D W1 R8 Z12
rectangle:FB6B0A9 SD24C1D W2 R8 Z12
node:FAEA79F SE9ECEF W1 CE9ECEF Z12
database,queue,actor,control,entity:FE95420 SD24C1D W1 Z12
folder:FB6B0A9 SEFB73E W2 R12 CEFB73E Z12
frame:FB6B0A9 S17A2B8 W2 R8 C17A2B8 Z12
cloud:FF2FCFE-EEE SF2FCFE W1 C772953 Z12
artifact:F772953 S6B254B W1 R8 CE9ECEF Z12
storage:FEFB73E SD7A538 W1 Z12
card,note:F17A2B8 S1592A6 W1 R8 Z12
stack:FE95420 R8 Z12
hexagon,label:FE95420 SD24C1D W1 R8 CE95420 Z12
person,action,process:FB6B0A9-AEA79F S9D968F W1 CE95420 Z12
agent:FEFB73E SF1BE51 W1 R8 C772953 Z12
file:F9D968F SE9ECEF W1 R8 CE9ECEF Z12
boundary,t/:SD24C1D W1 Z12
usecase:FE95420 SD24C1D W2 Z12
interface:FC93228 SDF382C W1 C772953 Z12
package:FAEA79F SE95420 W2 R12 CE95420 Z12
arrow:SE95420 W3 Z12
rectangle+,cloud+,database+,storage+,component+:FAEA79F SE95420
node+:SE95420
class:FE95420 SD24C1D W1 R8 C772953 Z11
object:FE95420 SD24C1D W1 R8 Z11
map,json:F- SD24C1D W1 R8 Z12
visibilityicon,a/stop,j/arrow:SD24C1D
class.header:FEB6536
stereotype:C772953 Z11
spotclass:FB6B0A9 S9D968F
spotinterface:FE24C41 SC93228
spotenum:FF1BE51 SD7A538
spotabstractclass:F4CBC5C S32A243
spotannotation:F2EABBF S1592A6
state:FEB6536 SD24C1D W1 R8 Z11
s/start,a/start:F17A2B8 SD24C1D
s/end:F- S17A2B8
s/branch,s/diamond:FB6B0A9 S9D968F W1
s/fork,s/syncbar:F38B44A
q/lifeline:SAEA79F W1
q/activation:F9D968F SD24C1D
q/group:FAEA79F SE95420 W1 R8 C772953 Z12
q/groupheader:FAEA79F S- W0 C17A2B8 Z12
q/separator:F772953 S772953 R8 CE9ECEF Z12
q/reference:S772953 W1 R8 C772953
q/referenceheader:FAEA79F S- W0 C772953 Z12
q/box:F- S772953 W1 R8 C772953 Z12
q/delay:C772953 Z12
a/activity,n/server:FE95420 SD24C1D W1 R8
a/diamond:FB6B0A9 S9D968F Z12
a/circle,g/undone,t/concise:F-
a/end:S17A2B8 W1
a/activitybar:F38B44A S38B44A
a/partition:SE95420 W1 R8 CE95420 Z12
a/swimlane:FB6B0A9-AEA79F S17A2B8 W2 CE95420 Z12
title:FB6B0A9-AEA79F S9D968F W1 R8 H0 CE95420 Z20
legend:FAEA79F S9D968F R8 CE9ECEF
mainframe:F- SD24C1D W1 R8
m/node:FAEA79F SE9ECEF W1 R8 P15 CE9ECEF Z12
m/arrow,w/arrow:SE95420 W3
w/node:FAEA79F SE9ECEF W1 R8 P15 CE9ECEF
j/node:FE95420-D24C1D SD24C1D W1 R20 N
j/highlight:FE95420-D24C1D N
g/task:FE95420 SE95420 R8 P6 G10 Z12
g/milestone:FAEA79F S9D968F C17A2B8 Z12 Yitalic
g/separator:F772953 S772953 CE9ECEF Z12 Ybold
g/timeline:FAEA79F SD24C1D Z12
g/closed:FD7A538
n/network:FE95420 SE95420 CD24C1D
n/group:FAEA79F SE95420 C772953
e/:F- SD24C1D Z12
r/:SD24C1D N''',
  'vibrant': r'''

document:FFFFFFF
component,rectangle,frame,artifact,card,stack,hexagon,agent,file,label,class,object,map,json,state,q/reference,q/box,a/activity,a/partition,mainframe,m/node,w/node,g/task,n/server:R7
database:F0FF S454645 C454645
folder,package:R10.5
queue:FFF6347 S454645 W1.5 CFFF
collections:FFF5F42 S454645 R7 C454645
actor:F454645 S454645 C454645
boundary,g/separator:S454645 C454645
control,entity:FFFE552 S454645 C454645
note:F7FFFD4 S454645 W1.5 R7 C454645
arrow,m/arrow,w/arrow:S454645
rectangle+,node+,frame+,cloud+,storage+,card+,component+,q/lifeline:S696969
package+,folder+:S696969 W1
q/participant:FFF6347 S454645 W1.5 R7 CFFF
q/group:S696969 W1 R7 C696969
q/groupheader:S696969 C454645
q/separator:S454645 W1 R7 C454645
legend:F- R7
n/group:S696969 C696969''',
};

/// The selectors of themes that do not take over the look of another.
const themedSelectors =
    'component,rectangle,node,database,folder,frame,cloud,artifact,'
    'storage,card,queue,stack,hexagon,person,agent,collections,'
    'file,actor,boundary,control,entity,usecase,interface,action,'
    'process,package,label,note,arrow,class,object,map,json,'
    'visibilityicon,class.header,stereotype,spotclass,spotinterface,'
    'spotenum,spotabstractclass,spotannotation,state,s/start,s/end,'
    's/branch,s/diamond,s/fork,s/syncbar,q/participant,q/lifeline,'
    'q/activation,q/group,q/groupheader,q/separator,q/reference,'
    'q/referenceheader,q/box,q/delay,a/activity,a/activitybar,'
    'a/partition,a/swimlane,title,legend,header,footer,caption,'
    'mainframe,m/node,m/arrow,w/node,w/arrow,j/node,j/arrow,'
    'j/highlight,g/task,g/milestone,g/undone,g/separator,g/timeline,'
    'g/closed,n/network,n/server,n/group,t/,e/,r/';
