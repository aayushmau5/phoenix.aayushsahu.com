package api

import "net/http"

type LoginResponse struct {
	Token string `json:"token"`
	Email string `json:"email"`
}

type Me struct {
	Email string `json:"email"`
}

// Login exchanges an email and password for a token. device names this
// machine in the server's session list.
func (c *Client) Login(email, password, device string) (LoginResponse, error) {
	var out LoginResponse
	in := map[string]string{"email": email, "password": password, "device": device}
	err := c.sendJSON(http.MethodPost, "/login", in, &out)
	return out, err
}

// Logout revokes the client's token on the server.
func (c *Client) Logout() error {
	return c.delete("/logout")
}

func (c *Client) Me() (Me, error) {
	var out Me
	err := c.getJSON("/me", &out)
	return out, err
}
