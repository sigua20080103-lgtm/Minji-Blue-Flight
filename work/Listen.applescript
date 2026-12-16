-- Only Minji's explicit music command invokes this script. Keep song names
-- and the contents of the library in Music. Return only a status code.
on run argv
    if (count of argv) is not 1 then return "invalid"
    set taskName to item 1 of argv
    if taskName is "check" then return "ready"
    if taskName is not "listen" then return "invalid"
    try
        with timeout of 10 seconds
            tell application id "com.apple.Music"
                -- Reuse an existing artist playlist only when all its artists match.
                set started to false
                try
                    set candidates to (every user playlist whose name contains "NewJeans" or name contains "New Jeans" or name is "njs")
                    repeat with candidate in candidates
                        set artistsFound to artist of every track of candidate
                        set dedicated to (count of artistsFound) > 0
                        repeat with anArtist in artistsFound
                            if (contents of anArtist) does not contain "NewJeans" then
                                set dedicated to false
                                exit repeat
                            end if
                        end repeat
                        if dedicated then
                            play (contents of candidate)
                            set started to true
                            exit repeat
                        end if
                    end repeat
                end try
                if not started then
                    set hits to search library playlist 1 for "NewJeans" only artists
                    set n to count of hits
                    if n is 0 then return "empty"
                    set firstPick to random number from 0 to (n - 1)
                    repeat with i from 0 to (n - 1)
                        set chosenTrack to item (1 + ((firstPick + i) mod n)) of hits
                        try
                            if (artist of chosenTrack contains "NewJeans") and (media kind of chosenTrack is song) then
                                play chosenTrack once true
                                set started to true
                                exit repeat
                            end if
                        end try
                    end repeat
                    if not started then return "empty"
                end if
                repeat 20 times
                    try
                        if player state is playing and artist of current track contains "NewJeans" then return "playing"
                    end try
                    delay 0.2
                end repeat
                return "unconfirmed"
            end tell
        end timeout
    on error errMsg number errNum
        if errNum is -1743 or errNum is -1744 then return "denied"
        return "unavailable"
    end try
end run
