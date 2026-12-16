(() => {
 const room = document.getElementById('screening');
 const films = [...room.querySelectorAll('video')];
 const tabs = [...room.querySelectorAll('.choicebar button')];
 const output = room.querySelector('output');
 let active = 0;
 function play(film) {
   output.textContent = '';
   film.play().catch(e => {
     if (e.name !== 'AbortError') output.textContent = '请点播放器里的播放键继续。';
   });
 }
 tabs.forEach((tab, i) => tab.addEventListener('click', () => {
   if(active === i) return;
   const old = films[active], next = films[i], playing = !old.paused, pos = old.ended ? 0 : old.currentTime;
   old.pause(); old.hidden = true; next.hidden = false;
   next.volume = old.volume; next.muted = old.muted; next.playbackRate = old.playbackRate;
   if(pos || next.currentTime) next.currentTime = pos;
   tabs[active].setAttribute('aria-pressed','false');
   tab.setAttribute('aria-pressed','true');
   active = i;
   const link = room.querySelector('a');
   link.href = next.src;
   link.textContent = '下载 ' + tabs[i].querySelector('strong').textContent;
   if(playing) play(next);
 }));
 room.querySelectorAll('[data-sec]').forEach(button => button.addEventListener('click', () => {
   const film = films[active];
   film.currentTime = Number(button.dataset.sec);
   play(film);
 }));
})();
