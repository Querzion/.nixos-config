{ pkgs, ... }:

{
  environment.systemPackages = with pkgs; [

    # Communication
    discord
    teams-for-linux

    # Mainstream browsers
    brave
    #chromium
    #google-chrome
    firefox
    #vivaldi
    #opera

    # Privacy-focused browsers
    #librewolf
    #ungoogled-chromium
    #tor-browser-bundle-bin

    # Alternative Firefox browsers
    #floorp
    #zen-browser

    # Alternative Chromium browsers
    #vivaldi-ffmpeg-codecs

    # Lightweight / specialized browsers
    #falkon
    #qutebrowser
    #epiphany

    # Other applications
    thunderbird
  ];
}
