function extract --description 'Safely unpack common archive formats'
    if test (count $argv) -eq 0
        echo 'usage: extract <archive> [archive...]' >&2
        return 1
    end

    set -l rc 0
    for file in $argv
        if not test -f "$file"
            echo "extract: file not found: $file" >&2
            set rc 1
            continue
        end

        set -l lower (string lower -- "$file")
        switch "$lower"
            case '*.tar.gz' '*.tgz'
                tar -xzf "$file"; or set rc 1
            case '*.tar.bz2' '*.tbz2'
                tar -xjf "$file"; or set rc 1
            case '*.tar.xz' '*.txz'
                tar -xJf "$file"; or set rc 1
            case '*.tar.zst' '*.tzst'
                tar --zstd -xf "$file"; or set rc 1
            case '*.tar.lz4'
                tar --use-compress-program=lz4 -xf "$file"; or set rc 1
            case '*.tar'
                tar -xf "$file"; or set rc 1
            case '*.zip'
                if command -q unzip
                    unzip "$file"; or set rc 1
                else if command -q bsdtar
                    bsdtar -xf "$file"; or set rc 1
                else
                    echo 'extract: unzip or bsdtar is required for .zip files' >&2
                    set rc 1
                end
            case '*.7z'
                if command -q 7z
                    7z x "$file"; or set rc 1
                else if command -q bsdtar
                    bsdtar -xf "$file"; or set rc 1
                else
                    echo 'extract: 7z or bsdtar is required for .7z files' >&2
                    set rc 1
                end
            case '*.rar'
                if command -q unrar
                    unrar x "$file"; or set rc 1
                else if command -q bsdtar
                    bsdtar -xf "$file"; or set rc 1
                else
                    echo 'extract: unrar or bsdtar is required for .rar files' >&2
                    set rc 1
                end
            case '*.gz'
                gzip -dk -- "$file"; or set rc 1
            case '*.bz2'
                bzip2 -dk -- "$file"; or set rc 1
            case '*.xz'
                xz -dk -- "$file"; or set rc 1
            case '*.zst'
                zstd -dk -- "$file"; or set rc 1
            case '*.deb'
                set -l outdir (basename -- "$file" .deb)
                mkdir -p -- "$outdir"
                if command -q bsdtar
                    bsdtar -xf "$file" -C "$outdir"; or set rc 1
                else if command -q ar
                    set -l abs (realpath -- "$file")
                    begin
                        cd -- "$outdir"; and ar x "$abs"
                    end; or set rc 1
                else
                    echo 'extract: bsdtar or ar is required for .deb files' >&2
                    set rc 1
                end
            case '*'
                echo "extract: unsupported archive format: $file" >&2
                set rc 1
        end
    end

    return $rc
end
