function yolo { claude --dangerously-skip-permissions @args }
function ag { agy --dangerously-skip-permissions @args }
function ar { agy --resume --dangerously-skip-permissions @args }

# General
function e { explorer . }
function c { code . }

function ytu { yt-dlp -U }
function yt {
    param(
        [Parameter(Mandatory=$true)]
        [string]$url
    )

    yt-dlp -f "bv*+ba/b" --merge-output-format mkv --embed-metadata --embed-thumbnail --write-subs --write-auto-subs --embed-subs $url
}

# Folder Shortcuts
function me { cd "D:\yashpz" }
function con { cd "D:\yashpz\Container" }
function cinema { cd "E:\zanzarukiya\cinema" }
function next { cd "D:\yashpz\Nextjs" }
function vid { cd "E:\zanzarukiya\cinema\Videos" }
function ples { cd "E:\zanzarukiya\cinema\New folder\New folder" }
