/*
 * حامل الراية - Supabase client
 * ضع Project URL و anon/public key من Supabase هنا.
 * لا تضع service_role key في هذا الملف مطلقاً.
 */
(function () {
  const SUPABASE_URL = 'https://xssfghmjueaskixezide.supabase.co';
  const SUPABASE_ANON_KEY = 'sb_publishable_bFT4fqjNFMDq70Xza0q_6A_mVkClpO1';

  const ready = !!(window.supabase &&
    SUPABASE_URL.startsWith('https://') &&
    !SUPABASE_URL.includes('YOUR-PROJECT') &&
    SUPABASE_ANON_KEY &&
    !SUPABASE_ANON_KEY.includes('YOUR_SUPABASE'));

  const client = ready
    ? window.supabase.createClient(SUPABASE_URL, SUPABASE_ANON_KEY)
    : null;

  async function rpc(name, params) {
    if (!client) throw new Error('SUPABASE_NOT_CONFIGURED');
    const { data, error } = await client.rpc(name, params);
    if (error) throw error;
    return data;
  }

  window.RayaDB = {
    configured: ready,

    async register({ name, sid, groupName, avatar }) {
      const result = await rpc('raya_register_participant', {
        p_full_name: name,
        p_student_id: sid,
        p_group_name: groupName || '',
        p_avatar: avatar || '🥷'
      });
      if (!result || !result.token) throw new Error('REGISTRATION_FAILED');
      return result;
    },

    async restore(sid, token) {
      return await rpc('raya_get_my_participant', {
        p_student_id: sid,
        p_access_token: token
      });
    },

    async saveProgress({ sid, token, score, solved, solvedAt, lab }) {
      return await rpc('raya_save_progress', {
        p_student_id: sid,
        p_access_token: token,
        p_total_score: Number(score) || 0,
        p_solved: solved || {},
        p_solved_at: solvedAt || {},
        p_lab_progress: lab || {}
      });
    },

    async adminSignIn(email, password) {
      if (!client) throw new Error('SUPABASE_NOT_CONFIGURED');
      const { data, error } = await client.auth.signInWithPassword({ email, password });
      if (error) throw error;
      return data;
    },

    async adminSignOut() {
      if (!client) return;
      const { error } = await client.auth.signOut();
      if (error) throw error;
    },

    async adminList() {
      if (!client) throw new Error('SUPABASE_NOT_CONFIGURED');
      const { data, error } = await client
        .from('raya_participants')
        .select('student_id,full_name,group_name,avatar,total_score,solved,solved_at,lab_progress,registered_at,updated_at')
        .order('total_score', { ascending: false });
      if (error) throw error;
      return (data || []).map(p => {
        const solved = p.solved || {};
        const main = Object.values(solved).reduce((sum, value) => sum + (Number(value) || 0), 0);
        const lab = Math.max(0, (Number(p.total_score) || 0) - main);
        return {
          sid: p.student_id,
          name: p.full_name,
          grp: p.group_name || '',
          avatar: p.avatar || '🥷',
          main,
          lab,
          total: Number(p.total_score) || main,
          n: Object.keys(solved).length,
          solves: p.solved_at || {},
          t: p.updated_at ? new Date(p.updated_at).getTime() : 0,
          registered_at: p.registered_at
        };
      });
    }
  };
})();
