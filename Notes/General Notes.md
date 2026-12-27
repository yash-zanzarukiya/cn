# General Notes

# create vite project
npm create vite@latest

# remove git repo
rm -fr .git

# Extract audio from video
ffmpeg -i video.mp4 -map 0:a -acodec libmp3lame audio.mp4