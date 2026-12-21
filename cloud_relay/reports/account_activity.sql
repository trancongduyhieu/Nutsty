-- Read-only account audit. Cloud identities are not a unique count of people.
-- Keep registration-only candidates visible for review; never delete or merge them here.
WITH synced AS (
    SELECT user_id,
           MAX(CASE WHEN kind IN ('play', 'progress') AND deleted = 0 THEN 1 ELSE 0 END) AS listening_history,
           MAX(CASE WHEN kind IN ('playlist', 'favorite', 'liked') AND deleted = 0 THEN 1 ELSE 0 END) AS saved_music
    FROM nutsty_sync_items
    GROUP BY user_id
),
event_signals AS (
    SELECT user_id, MAX(explicit_action) AS explicit_action
    FROM (
        SELECT from_user_id AS user_id, event_type IN
               ('chat_message', 'chat_bubble', 'friend_request', 'friend_accepted',
                'friend_removed', 'listen_invite', 'track_suggest', 'mixtape_reply') AS explicit_action
        FROM nutsty_events
        UNION ALL
        SELECT to_user_id AS user_id, 0 AS explicit_action FROM nutsty_events
    )
    GROUP BY user_id
),
signals AS (
    SELECT
        u.tag,
        datetime(u.created_at / 1000, 'unixepoch', '+7 hours') AS registered_vn,
        lower(trim(u.username)) IN ('', 'user', 'nutsty user', 'khách', 'guest') AS default_name,
        EXISTS (SELECT 1 FROM nutsty_users neighbor
                WHERE neighbor.id != u.id
                  AND neighbor.created_at BETWEEN u.created_at - 250 AND u.created_at + 250
                  AND lower(trim(neighbor.username)) IN ('', 'user', 'nutsty user', 'khách', 'guest')
        ) AS nearby_registration,
        u.last_active_at >= unixepoch('now') * 1000 - 35000 AS online,
        CASE WHEN json_valid(u.now_playing)
             THEN json_extract(u.now_playing, '$.is_playing') = 1
                  AND u.last_active_at >= unixepoch('now') * 1000 - 35000
             ELSE 0 END AS playing_now,
        COALESCE(s.listening_history, 0) AS listening_history,
        COALESCE(s.saved_music, 0) AS saved_music,
        (
            EXISTS (SELECT 1 FROM nutsty_friendships f
                    WHERE (f.user_id_1 = u.id OR f.user_id_2 = u.id) AND f.status = 'accepted')
            OR EXISTS (SELECT 1 FROM nutsty_notes n WHERE n.user_id = u.id)
            OR EXISTS (SELECT 1 FROM nutsty_mixtapes m WHERE m.sender_id = u.id)
            OR COALESCE(e.explicit_action, 0)
        ) AS social_activity,
        (
            u.last_active_at = u.created_at AND u.updated_at = u.created_at
            AND s.user_id IS NULL
            AND NOT EXISTS (SELECT 1 FROM nutsty_friendships f WHERE f.user_id_1 = u.id OR f.user_id_2 = u.id)
            AND e.user_id IS NULL
            AND NOT EXISTS (SELECT 1 FROM nutsty_notes n WHERE n.user_id = u.id)
            AND NOT EXISTS (SELECT 1 FROM nutsty_mixtapes m WHERE m.sender_id = u.id OR m.recipient_id = u.id)
        ) AS registration_only
    FROM nutsty_users u
    LEFT JOIN synced s ON s.user_id = u.id
    LEFT JOIN event_signals e ON e.user_id = u.id
)
SELECT tag, registered_vn, default_name, nearby_registration, online, COALESCE(playing_now, 0) AS playing_now,
       listening_history, saved_music, social_activity,
       CASE
           WHEN listening_history OR playing_now THEN 'playback_evidence'
           WHEN saved_music OR social_activity THEN 'other_activity'
           WHEN default_name AND registration_only THEN 'registration_only_candidate'
           ELSE 'unconfirmed'
       END AS evidence
FROM signals
ORDER BY registered_vn DESC, tag;
