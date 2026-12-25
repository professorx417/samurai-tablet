local P={};P.__index=P
function P.new(entries,api)return setmetatable({entries=entries,api=api},P)end
function P:playCurrent()
 local e=self.queue and self.entries[self.queue[self.index]]
 if not e then self:cancel();return end
 self.entry=e;self.line=1;self.seenPlaying=false;self.api.play(e)
end
function P:start(indices)
 self:cancel();self.queue=indices;self.index=1;self:playCurrent()
end
function P:cancel()
 self.queue=nil;self.entry=nil
 self.api.stop()
end
function P:update(ms,total,playing,active)
 if not self.entry then return end
 if not active then self.queue=nil;self.entry=nil;return end
 if not playing and not self.seenPlaying then return end
 local seconds=ms/1000
 while self.line<=#self.entry.lines and self.entry.lines[self.line].at<=seconds do
  local line=self.entry.lines[self.line]
  if seconds<line.at+line.duration then self.api.speak(line,seconds-line.at)end
  self.line=self.line+1
 end
 if playing then self.seenPlaying=true end
 if (total>0 and ms>=total-20)or(self.seenPlaying and not playing)then
  self.index=self.index+1;self:playCurrent()
 end
end
return P
