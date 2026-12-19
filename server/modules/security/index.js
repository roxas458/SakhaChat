'use strict';
const privacy=require('./privacy');
const identity=require('./identity');
function registerSecurity({app,db,auth,io,refreshPresence}){
 privacy(app,db,auth,io,refreshPresence);
 identity(app,db,auth);
}
module.exports={registerSecurity,digest:privacy.digest};
