"""Review actual GLBs after a round trip through the Blender importer."""
from forms import *
import sys

def load(folder,name,pos=(0,0,0),R=None,team=None):
    bpy.ops.import_scene.gltf(filepath=str(MODELS/folder/(name+'.glb')))
    for ob in bpy.context.selected_objects:
        if ob.type != 'MESH':
            continue
        if R:
            ob.rotation_mode="XYZ"
            ob.rotation_euler=(TO_BLENDER @ R @ TO_BLENDER.inverted()).to_euler()
        ob.location=TO_BLENDER @ V(pos)
        if team:
            for slot in ob.material_slots:
                if slot.material.name.startswith('PlayerColor'):
                    tree=slot.material.node_tree
                    base=tree.nodes['Principled BSDF'].inputs['Base Color']
                    # The glTF importer multiplies the white tint mask by P1 green.
                    for link in list(base.links):
                        tree.links.remove(link)
                    base.default_value=linear(team)
        ob.select_set(False)

def light(pos,target,power,size,color=(1,.86,.68),kind='AREA',width=None):
    d=bpy.data.lights.new('Studio',kind)
    d.energy=power
    if kind=='AREA':
        d.shape='RECBAOLE'
        d.size=size
        d.size_y=width or size
    if kind=='SUN':
        d.angle=size
    d.color=color
    ob=bpy.data.objects.new('Studio',d)
    bpy.context.collection.objects.link(ob)
    ob.location=TO_BLENDER@V(pos)
    ob.rotation_euler=(TO_BLENDER@(V(target)-V(pos))).to_track_quat('-Z','Y').to_euler()
def setup():
    reset()
    s=bpy.context.scene
    s.render.engine='CYCLES'
    s.cycles.samples=24
    s.cycles.max_bounces=5
    s.cycles.use_denoising=True
    s.cycles.use_adaptive_sampling=True
    s.cycles.adaptive_threshold=.06
    s.render.resolution_percentage=100
    s.render.image_settings.file_format='PNG'
    s.view_settings.view_transform='AgX'
    s.view_settings.look='AgX - Medium High Contrast'
    s.world=bpy.data.worlds.new('Softbox')
    s.world.use_nodes=True
    bg=s.world.node_tree.nodes['Background']
    bg.inputs['Color'].default_value=(.47,.56,.71,1)
    bg.inputs['Strength'].default_value=.55
    return s
def render(name,pos,target,span,width,height,dof=None,output=None):
    s=bpy.context.scene
    c=bpy.data.cameras.new('Portrait')
    cam=bpy.data.objects.new('Portrait',c)
    bpy.context.collection.objects.link(cam)
    s.camera=cam
    cam.location=TO_BLENDER @ V(pos)
    direction=TO_BLENDER @ (V(target)-V(pos))
    cam.rotation_euler=direction.to_track_quat('-Z','Y').to_euler()
    if dof:
        c.lens=36*direction.length/span
        c.dof.use_dof=True
        c.dof.focus_distance=direction.length
        c.dof.aperture_fstop=dof
    else:
        c.type='ORTHO'
        c.ortho_scale=span
    s.render.resolution_x=width
    s.render.resolution_y=height
    s.render.filepath=str(output or PREVIEWS/(name+'_preview.png'))
    bpy.ops.render.render(write_still=True)
def studio():
    floor=mat('Ink velvet','1E3445',.54)
    box(floor,(0,-.135,0),(25,.2,30))
    finish('Stage')
    light((-3,4,2.9),(0,.8,0),360,3,(1,.81,.68),width=1.6)
    light((4,2,2),(0,1,0),190,1.45,(.65,.85,1),width=3)
    light((.6,3,-2.6),(0,1,0),510,4,(1,.71,.38),width=.75)
    light((-3,1,-1.4),(0,.7,0),95,1,(.51,.81,1),width=.4)
def lineup():
    setup()
    studio()
    colors=['2FC44F','2E86F5','F5C724','E3392E']
    graphite=mat('Pedestal','243040',.28,.33)
    for i,hat in enumerate(['spiky','conical','bun','headband']):
        base=V(((i-1.5)*1.25,0,0))
        heading=rot([-57,-74,-112,-125][i],'Y')
        trim=mat('Lacquer',colors[i],.31,.2)
        cylinder(graphite,base-.035*Y,base,.528,64,bevel=.013)
        hoop(trim,base-.008*Y,.523,.007,n=64)
        hoop(trim,base,.467,.003,n=64)
        finish('Plinth')
        def part(name,p,turn=Matrix.Identity(3)):
            load('fighter_parts',name,base+heading@V(p),heading@turn,colors[i])
        part('pelvis',(0,.731,0))
        part('torso',(0,.979,0))
        turn=rot([6,3,4,-6][i],'Y')@rot([3,8,-3,1][i])
        part('head',(0,1.342,0),turn)
        part('hat_p%d_%s'%(i+1,hat),(0,1.342,0),turn)
        for s in [-1,1]:
            hip=V((0,.676,s*.084))
            thigh=rot(-s*17,'X')@rot(7)
            knee=hip-thigh@Y*.316
            part('upper_leg',hip-thigh@Y*.153,thigh)
            part('lower_leg',(knee.x-.021,.190,knee.z+s*.019),rot(-s*12,'Y'))
            shoulder=V((0,1.073,.189*s))
            arm=rot(-s*[32,41,22,36][i],'X')@rot([9,-10,12,2][i])
            elbow=shoulder-arm@Y*.244
            part('upper_arm',shoulder-arm@Y*.117,arm)
            bend=([123,25,139,104] if s==1 else [42,135,70,131])[i]
            fore=rot(-s*19,'Y')@rot(bend)
            part('lower_arm',elbow-fore@Y*.129,fore)
    render('fighter',(0,2.68,10),(0,.855,0),5.19,1920,860)

def build():
    PREVIEWS.mkdir(exist_ok=True)
    subset=[g for g in ('lineup','weapons','courtyard') if g in sys.argv]
    for name in subset or ('lineup','weapons','courtyard'):
        globals()[name]()

def weapons():
    setup()
    studio()
    def prop(name,p,R=Matrix.Identity(3)):
        load('weapons',name,p,R)
    prop('staff',(0,.012,.66),rot(90))
    prop('nunchaku_handle',(-.65,.005,.331),rot(21,'Y')@rot(-90)@rot(90,'Y'))
    prop('shuriken',(-.156,-.022,.349),rot(-90,'X')@rot(19))
    prop('clay_pot',(-.727,.19,-.14))
    prop('weapon_crate',(-.165,.24,-.18),rot(-19,'Y'))
    prop('noodle_box',(.399,.115,-.01),rot(13,'Y'))
    prop('chi_idol',(.79,.155,-.018),rot(-17,'Y'))
    render('weapons',(0,3.8,4.75),(0,.168,.086),2.31,1800,1120)

def courtyard():
    s=setup()
    load('arena','lantern_cliff_courtyard')
    light((5,8,7),(0,0,0),3.06,.142,(1,.712,.446),'SUN')
    light((-5,5,-6),(0,0,0),1.26,.24,(.604,.721,1),'SUN')
    light((-7,10,-9),(-3,0,0),1490,8,(1,.535,.24))
    # The in-game arena supplies its own lights and ProceduralSkyMaterial.
    tree=s.world.node_tree
    links=tree.links
    bg=tree.nodes['Background']
    bg.inputs['Strength'].default_value=.707
    coord=tree.nodes.new('ShaderNodeTexCoord')
    split=tree.nodes.new('ShaderNodeSeparateXYZ')
    links.new(coord.outputs['Normal'],split.inputs['Vector'])
    value=tree.nodes.new('ShaderNodeMapRange')
    value.inputs[1].default_value=-.397
    value.inputs[2].default_value=.226
    links.new(split.outputs['Z'],value.inputs[0])
    colors=tree.nodes.new('ShaderNodeValToRGB')
    grad=colors.color_ramp
    grad.elements[0].color=(.54,.28,.22,1)
    grad.elements[1].color=(1.25,.431,.157,1)
    grad.elements.new(.325).color=(2.97,1.08,.345,1)
    grad.elements.new(.61).color=(3.61,1.84,.663,1)
    links.new(value.outputs[0],colors.inputs[0])
    camera_ray=tree.nodes.new('ShaderNodeLightPath')
    mix=tree.nodes.new('ShaderNodeMixRGB')
    mix.inputs[1].default_value=(.573,.551,.655,1)
    links.new(camera_ray.outputs['Is Camera Ray'],mix.inputs[0])
    links.new(colors.outputs[0],mix.inputs[2])
    links.new(mix.outputs[0],bg.inputs[0])
    for x,y,z in [(-4.5,4.4,-2.4),(.5,6.2,-2.5),(5.5,4.4,-2.4)]:
        light((x,y,z),(x,y-1,z),64,1,(1,.412,.102),'POINT')
    render('arena',(.13,3.391,21.8),(.13,2.84,0),26.71,1920,1080,.056)
