'use strict';
module.exports=(err,req,res,next)=>{if(res.headersSent)return next(err);console.error('Request failed',err.code||err.name);const status=[400,413,415,429].includes(err.status)?err.status:500;res.status(status).json({error:'Request failed'});};
