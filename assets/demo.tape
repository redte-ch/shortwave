Output assets/demo.gif

Set Shell "bash"
Set Theme "nord"
Set FontSize 18
Set Width 1600
Set Height 440
Set Padding 30
Set TypingSpeed 35ms
Set CursorBlink false

Hide
Type "export PATH=$PWD/_build/default/bin:$PATH && clear && assets/demo.sh"
Enter
Sleep 4s
Show

Sleep 500ms
Type `{"op":"hello","name":"bob"}`
Enter
Sleep 400ms
Type `{"op":"tune","channel":"ops"}`
Enter
Sleep 400ms
Type `{"op":"subscribe"}`
Enter
Sleep 800ms

Ctrl+B
Type "o"
Sleep 400ms
Type `{"op":"hello","name":"alice"}`
Enter
Sleep 400ms
Type `{"op":"send","channel":"ops","type":"request","body":"Which branch are you on?"}`
Enter
Sleep 1500ms

Ctrl+B
Type "o"
Sleep 400ms
Type `{"op":"inbox"}`
Enter
Sleep 1500ms
Type `{"op":"send","to":"alice","type":"reply","re":"1","body":"main"}`
Enter
Sleep 800ms

Ctrl+B
Type "o"
Sleep 400ms
Type `{"op":"inbox"}`
Enter
Sleep 4s
