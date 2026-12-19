'use strict';
module.exports=db=>({findSession:token=>db.prepare('SELECT user_id FROM sessions WHERE token = ? AND expires_at > CURRENT_TIMESTAMP').get(token)});
