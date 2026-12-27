-- Camera stays free
start_driving()

check(not world.cam.attached and world.attach_calls == 0, "the driving camera stays detached from the car")
check(behind() > 7, string.format("and it stays behind the car (%.1f m)", behind()))
