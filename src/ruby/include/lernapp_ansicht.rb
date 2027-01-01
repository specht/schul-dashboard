# Lern-Apps, the student view (doc/Lern-Apps.md, »Schüleransicht«): a teacher
# opens an app she gave as the students of that assignment get it – its
# settings and, at level 2, the assignment – to see it or show it to the
# class. /lernapp/login?app=…&ansicht=<assignment> gives a token of its own:
#
#   (:LernAppToken {token, app, ansicht: <assignment>, created, expires})-[:FOR]->(:User)
#
# As nobody in particular: role student, no name, no sums of the class.
# Nothing is saved: the script keeps the state in the tab (sessionStorage),
# and such a token opens only the routes below – whatever a page sends,
# nothing reaches the teacher's own state, the overview or »Nutzung«.

class Main < Sinatra::Base
    # session: what ready() tells; feedback, fehler: reports to the app's
    # teacher (a mistake seen here is one the students have too)
    LERNAPP_ANSICHT_ROUTES = %w(session feedback fehler).map { |x| "/api/lernapp/v1/#{x}" }.freeze

    def lernapp_ansicht_url(app_id, assignment_id)
        "#{WEB_ROOT}/lernapp/login?app=#{CGI.escape(app_id)}&ansicht=#{CGI.escape(assignment_id)}"
    end

    # the assignment of this app this teacher gave, or nil
    def lernapp_ansicht_assignment(id, app_id, email)
        return nil unless id.is_a?(String) && id =~ /\A[0-9A-Za-z]{8,64}\z/
        row = neo4j_query(<<~END_OF_QUERY, :id => id, :app => app_id, :email => email).first
            MATCH (:User {email: $email})<-[:BY]-(x:LernAppAssignment {id: $id})-[:FOR_APP]->(:LernApp {id: $app, status: 'aktiv'})
            RETURN x;
        END_OF_QUERY
        row && row['x']
    end

    def lernapp_ansicht_login(id, assignment_id, path)
        app = lernapp_needing_login(id)
        halt 404, 'Diese Lern-App gibt es nicht.' if app.nil?
        path = LernAppOrigin.return_path(path)
        unless user_logged_in?
            here = "#{lernapp_ansicht_url(app[:id], assignment_id.to_s)}&path=#{CGI.escape(path)}"
            redirect "#{WEB_ROOT}/login?return_to=#{CGI.escape(here)}", 303
        end
        halt 403, 'Die Schüleransicht gibt es nur für Lehrkräfte.' unless teacher_logged_in?
        x = lernapp_ansicht_assignment(assignment_id, app[:id], @session_user[:email])
        halt 404, 'Diese Zuweisung gibt es nicht (mehr).' if x.nil?
        token = lernapp_new_token(app[:id], :ansicht => x[:id])
        redirect lernapp_zugang_url(lernapp_origin(app[:id]), token, path), 303
    end

    # what lernapp_token! gives for such a token: the assignment as it is now
    def lernapp_ansicht_token!(t, assignment_id)
        halt 403 unless LERNAPP_ANSICHT_ROUTES.include?(request.path)
        halt 401 unless t[:as_teacher]
        x = lernapp_ansicht_assignment(assignment_id, t[:app][:id], t[:email])
        halt 401 if x.nil?
        t.merge(:ansicht => x, :as_teacher => false)
    end
end
