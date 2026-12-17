-- UTC. Do not run drills on store equipment or on operator PCs.
select cron.schedule('waterbe-guard-tick','* * * * *','select waterbe_guard.tick()');
select cron.schedule('waterbe-drive-drill','17 19 * * *','select waterbe_guard.request_drill()');
