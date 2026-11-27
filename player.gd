extends Sprite2D

var speed = 300

func _process(delta):
	if Input.is_key_pressed(KEY_D):
		position.x += speed * delta

	if Input.is_key_pressed(KEY_A):
		position.x -= speed * delta

	if Input.is_key_pressed(KEY_W):
		position.y -= speed * delta

	if Input.is_key_pressed(KEY_S):
		position.y += speed * delta
