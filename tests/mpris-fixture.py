#!/usr/bin/env python3
"""Private-bus fixture only; no real media or audio is opened."""
import dbus
import dbus.service
from dbus.mainloop.glib import DBusGMainLoop
from gi.repository import GLib
import os
from pathlib import Path
DBusGMainLoop(set_as_default=True)
bus = dbus.SessionBus()
name = dbus.service.BusName('org.mpris.MediaPlayer2.iiNativeFixture', bus)
class Player(dbus.service.Object):
    def __init__(self):
        super().__init__(bus, '/org/mpris/MediaPlayer2')
        self.state='Paused'
    def props(self, iface):
        if iface == 'org.mpris.MediaPlayer2':
            return {'CanQuit':False,'CanRaise':True,'HasTrackList':False,'Identity':'II Native Fixture','SupportedUriSchemes':dbus.Array([],signature='s'),'SupportedMimeTypes':dbus.Array([],signature='s')}
        return {'PlaybackStatus':self.state,'LoopStatus':'None','Rate':1.0,'Shuffle':False,'Metadata':dbus.Dictionary({'mpris:trackid':dbus.ObjectPath('/fixture/track1'),'mpris:length':dbus.Int64(180000000),'xesam:title':'Original QML Test','xesam:artist':dbus.Array(['Fixture Artist'],signature='s'),'xesam:album':'Private Test','mpris:artUrl':Path(os.environ['FIXTURE_ART']).as_uri()},signature='sv'),'Volume':0.5,'Position':dbus.Int64(0),'MinimumRate':1.0,'MaximumRate':1.0,'CanGoNext':True,'CanGoPrevious':True,'CanPlay':True,'CanPause':True,'CanSeek':True,'CanControl':True}
    @dbus.service.method('org.freedesktop.DBus.Properties',in_signature='s',out_signature='a{sv}')
    def GetAll(self,iface):return self.props(iface)
    @dbus.service.method('org.freedesktop.DBus.Properties',in_signature='ss',out_signature='v')
    def Get(self,iface,key):return self.props(iface)[key]
    @dbus.service.method('org.freedesktop.DBus.Properties',in_signature='ssv',out_signature='')
    def Set(self,iface,key,value):self.record('Set '+key)
    @dbus.service.signal('org.freedesktop.DBus.Properties',signature='sa{sv}as')
    def PropertiesChanged(self,iface,changed,invalid):pass
    def record(self,method):
        with open(os.environ['FIXTURE_LOG'],'a') as f:f.write(method+'\n')
    @dbus.service.method('org.mpris.MediaPlayer2',in_signature='',out_signature='')
    def Raise(self):self.record('Raise')
    @dbus.service.method('org.mpris.MediaPlayer2.Player',in_signature='',out_signature='')
    def PlayPause(self):
        self.record('PlayPause');self.state='Playing' if self.state=='Paused' else 'Paused'
        self.PropertiesChanged('org.mpris.MediaPlayer2.Player',{'PlaybackStatus':self.state},[])
    @dbus.service.method('org.mpris.MediaPlayer2.Player',in_signature='',out_signature='')
    def Play(self):self.record('PlayPause');self.state='Playing'
    @dbus.service.method('org.mpris.MediaPlayer2.Player',in_signature='',out_signature='')
    def Pause(self):self.record('PlayPause');self.state='Paused'
    @dbus.service.method('org.mpris.MediaPlayer2.Player',in_signature='',out_signature='')
    def Next(self):self.record('Next')
    @dbus.service.method('org.mpris.MediaPlayer2.Player',in_signature='',out_signature='')
    def Previous(self):self.record('Previous')
    @dbus.service.method('org.mpris.MediaPlayer2.Player',in_signature='x',out_signature='')
    def Seek(self,offset):self.record('Seek')
    @dbus.service.method('org.mpris.MediaPlayer2.Player',in_signature='ox',out_signature='')
    def SetPosition(self,track,position):self.record('SetPosition')
player=Player()
GLib.MainLoop().run()
