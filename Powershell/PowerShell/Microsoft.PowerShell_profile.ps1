# Agents
function c { claude --dangerously-skip-permissions @args }
function a { agy --dangerously-skip-permissions @args }
function ar { agy --conversation --dangerously-skip-permissions @args }

# Git
function gs { git status }
function ga { git add . }
function com { git commit -m @args }

# General
function e { explorer . }
function c { code . }

# Folders
function me { cd "D:\yashpz" }
function cn { cd "D:\yashpz\Container" }
function cinema { cd "E:\zanzarukiya\cinema" }
function next { cd "D:\yashpz\Nextjs" }
function vid { cd "E:\zanzarukiya\cinema\Videos" }
function ples { cd "E:\zanzarukiya\cinema\New folder\New folder" }

# Misc
function ytu { yt-dlp -U }
function yt {
    param(
        [Parameter(Mandatory=$true)]
        [string]$url
    )

    yt-dlp -f "bv*+ba/b" --merge-output-format mkv --embed-metadata --embed-thumbnail --write-subs --write-auto-subs --embed-subs $url
}

