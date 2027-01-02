sub Main(args as Object)
    screen = CreateObject("roSGScreen")
    port = CreateObject("roMessagePort")
    screen.SetMessagePort(port)
    scene = screen.CreateScene("MainScene")
    screen.Show()

    if args <> invalid
        scene.launchArgs = args
    end if

    input = CreateObject("roInput")
    if input <> invalid then input.SetMessagePort(port)

    while true
        msg = wait(0, port)
        if type(msg) = "roSGScreenEvent"
            if msg.IsScreenClosed() then return
        else if type(msg) = "roInputEvent"
            scene.callFunc("handleDeepLink", msg.GetInfo())
        end if
    end while
end sub
